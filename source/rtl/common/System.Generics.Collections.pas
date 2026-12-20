{
    This file is part of the Free Pascal/NewPascal run time library.
    Copyright (c) 2014 by Maciej Izak (hnb)
    member of the NewPascal development team (http://newpascal.org)

    Copyright(c) 2004-2018 DaThoX

    It contains the generics collections library

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

    Acknowledgment

    Thanks to Sphere 10 Software (http://sphere10.com) for sponsoring
    many new types and major refactoring of entire library

    Thanks to mORMot (http://synopse.info) project for the best implementations
    of hashing functions like crc32c and xxHash32 :)

 **********************************************************************}

unit System.Generics.Collections;

{$MODE DELPHI}{$H+}
{$MACRO ON}
{$COPERATORS ON}
{$WARNINGS OFF}
{$HINTS OFF}
{$NOTES OFF}
{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

uses
    RtlConsts, Classes, SysUtils, System.Internal.Generics.MemoryExpanders, System.Generics.Defaults,
    System.Internal.Generics.Helpers, System.Internal.Generics.Strings, Types, Rtti, TypInfo;

{.$define EXTRA_WARNINGS}

type
  EAVLTree = class(Exception);
  EIndexedAVLTree = class(EAVLTree);

  TDuplicates = Classes.TDuplicates;

  // bug #24254 workaround
  // should be TArray = record class procedure Sort<T>(...) etc.
  TBinarySearchResult = record
    FoundIndex, CandidateIndex: SizeInt;
    CompareResult: SizeInt;
  end;

  TArray = record
    class procedure Sort<T>(var AValues: array of T); static; overload;
    class procedure Sort<T>(var AValues: array of T;
      const AComparer: IComparer<T>); static; overload;
    class procedure Sort<T>(var AValues: array of T;
      const AComparer: IComparer<T>; AIndex, ACount: SizeInt); static; overload;
    class function BinarySearch<T>(const AValues: array of T; const AItem: T;
      out AFoundIndex: SizeInt; const AComparer: IComparer<T>;
      AIndex, ACount: SizeInt): Boolean; static; overload;
    class function BinarySearch<T>(const AValues: array of T; const AItem: T;
      out AFoundIndex: SizeInt; const AComparer: IComparer<T>): Boolean; static; overload;
    class function BinarySearch<T>(const AValues: array of T; const AItem: T;
      out AFoundIndex: SizeInt): Boolean; static; overload;
    class function BinarySearch<T>(const AValues: array of T; const AItem: T;
      out AFoundIndex: Integer; const AComparer: IComparer<T>;
      AIndex, ACount: Integer): Boolean; static; overload;
    class function BinarySearch<T>(const AValues: array of T; const AItem: T;
      out AFoundIndex: Integer; const AComparer: IComparer<T>): Boolean; static; overload;
    class function BinarySearch<T>(const AValues: array of T; const AItem: T;
      out AFoundIndex: Integer): Boolean; static; overload;
    class procedure Copy<T>(const ASource: array of T;
      var ADestination: array of T; ASourceIndex, ADestIndex,
      ACount: NativeInt); static; overload;
    class procedure Copy<T>(const ASource: array of T;
      var ADestination: array of T; ACount: NativeInt); static; overload;
    { Delphi 12's: the index of AItem (compared with AComparer, else the
      default comparer) in AValues, -1 if absent; Contains: IndexOf >= 0 }
    class function IndexOf<T>(const AValues: array of T; const AItem: T): SizeInt; static; overload;
    class function IndexOf<T>(const AValues: array of T; const AItem: T;
      const AComparer: IComparer<T>): SizeInt; static; overload;
    class function LastIndexOf<T>(const AValues: array of T; const AItem: T): SizeInt; static; overload;
    class function LastIndexOf<T>(const AValues: array of T; const AItem: T;
      const AComparer: IComparer<T>): SizeInt; static; overload;
    class function Contains<T>(const AValues: array of T; const AItem: T): Boolean; static; overload;
    class function Contains<T>(const AValues: array of T; const AItem: T;
      const AComparer: IComparer<T>): Boolean; static; overload;
  end;

  { Integers sorted with their own order (the default comparer's): TArrayHelper<T>.QuickSort sends them here instead
    of calling the comparer for every comparison (a quarter of TList<Integer>.Sort's time). AWidth 4 or 8, ASigned. }
  procedure SortOrdinals(AValues: Pointer; ACount: SizeInt; AWidth: Integer; ASigned: Boolean);

type
  { compares the items at ALeft and ARight for SortRaw; AContext is the caller's }
  TRawItemCompare = function(AContext, ALeft, ARight: Pointer): Integer;

  { Sorts ACount items of AWidth bytes at AValues by ACompare: introsort (median of three, insertion sort for short
    runs, heap sort past the depth limit). Items only change places by swapping their bytes, so the array is a
    permutation of the original at every moment - a comparer that raises leaves every managed item owned once.
    TList<T>.Sort runs on it: one shared routine instead of a TArrayHelper<T> specialized into each unit that
    specializes a list (a third of a TList<T>'s ppu). Not for items whose address matters to them. }
  procedure SortRaw(AValues: Pointer; ACount, AWidth: SizeInt; ACompare: TRawItemCompare; AContext: Pointer);

type
  TCustomArrayHelper<T> = class abstract
  private
    type
      // bug #24282
      TComparerBugHack = TComparer<T>;
  protected
    class procedure QuickSort(var AValues: array of T; ALeft, ARight: SizeInt; const AComparer: IComparer<T>);
      virtual; abstract;
  public
    class procedure Sort(var AValues: array of T); overload;
    class procedure Sort(var AValues: array of T;
      const AComparer: IComparer<T>);   overload;
    class procedure Sort(var AValues: array of T;
      const AComparer: IComparer<T>; AIndex, ACount: SizeInt); overload;

    class function BinarySearch(const AValues: array of T; const AItem: T;
      out ASearchResult: TBinarySearchResult; const AComparer: IComparer<T>;
      AIndex, ACount: SizeInt): Boolean; virtual; abstract; overload;
    class function BinarySearch(const AValues: array of T; const AItem: T;
      out AFoundIndex: SizeInt; const AComparer: IComparer<T>;
      AIndex, ACount: SizeInt): Boolean; virtual; abstract; overload;
    class function BinarySearch(const AValues: array of T; const AItem: T;
      out AFoundIndex: SizeInt; const AComparer: IComparer<T>): Boolean; overload;
    class function BinarySearch(const AValues: array of T; const AItem: T;
      out AFoundIndex: SizeInt): Boolean; overload;
    class function BinarySearch(const AValues: array of T; const AItem: T;
      out ASearchResult: TBinarySearchResult; const AComparer: IComparer<T>): Boolean; overload;
    class function BinarySearch(const AValues: array of T; const AItem: T;
      out ASearchResult: TBinarySearchResult): Boolean; overload;
  end {$ifdef EXTRA_WARNINGS}experimental{$endif}; // will be renamed to TCustomArray (bug #24254)

  { TArrayHelper }

  TArrayHelper<T> = class(TCustomArrayHelper<T>)
  private
    type
      PT = ^T;
    class procedure QSort(p: PT; n, reasonable: SizeUint; const cmp: IComparer<T>); static;
    class function Median(p: PT; n: SizeUint; const cmp: IComparer<T>): PT; static;
    class procedure HeapSort(p: PT; n: SizeUint; const cmp: IComparer<T>); static;
    class procedure HeapReplacePessimistic(q: PT; nq, id: SizeUint; const item: T; const cmp: IComparer<T>); static;
  protected
    class procedure QuickSort(var AValues: array of T; ALeft, ARight: SizeInt; const AComparer: IComparer<T>); override;
  public
    class function BinarySearch(const AValues: array of T; const AItem: T;
      out ASearchResult: TBinarySearchResult; const AComparer: IComparer<T>;
      AIndex, ACount: SizeInt): Boolean; override; overload;
    class function BinarySearch(const AValues: array of T; const AItem: T;
      out AFoundIndex: SizeInt; const AComparer: IComparer<T>;
      AIndex, ACount: SizeInt): Boolean; override; overload;
    class function Concat(const Args: array of TArray<T>): TArray<T>; static;
    class function IndexOf(const Args: array of T; Const aItem : T; const AComparer: IComparer<T>) : SizeInt; overload;
    class function IndexOf(const Args: array of T; Const aItem : T) : SizeInt; overload;
    class function FirstIndexOf(const Args: array of T; const aItem: T; const AComparer: IComparer<T>): SizeInt; overload;
    class function FirstIndexOf(const Args: array of T; const aItem: T): SizeInt; overload;
    class function LastIndexOf(const Args: array of T; Const aItem : T; const AComparer: IComparer<T>) : SizeInt; overload;
    class function LastIndexOf(const Args: array of T; Const aItem : T) : SizeInt; overload;
    class function Min(const Args: array of T; const AComparer: IComparer<T>; const aDefault : T) : T; overload;
    class function Min(const Args: array of T; const aDefault : T) : T; overload;
    class function Max(const Args: array of T; const AComparer: IComparer<T>; const aDefault : T) : T; overload;
    class function Max(const Args: array of T; const aDefault : T) : T; overload;
    class procedure Copy(const aSource: array of T; var aDestination: array of T; aCount: NativeInt); overload;
    class procedure Copy(const aSource: array of T; var aDestination: array of T; aSourceIndex, aDestIndex, aCount: SizeInt); overload;
    class procedure Reverse(const aSource: Tarray<T>; var aTarget : TArray<T>);
    class function Contains(const Args: array of T; const aItem: T; const AComparer: IComparer<T>) : Boolean;
  end {$ifdef EXTRA_WARNINGS}experimental{$endif}; // will be renamed to TArray (bug #24254)

  { the Classes type, as in Delphi }
  TCollectionNotification = Classes.TCollectionNotification;

const
  { its values too: an alias of another unit's enumeration brings the type
    without them, and a unit that uses this one alone writes cnAdded }
  cnAdding = Classes.cnAdding;
  cnAdded = Classes.cnAdded;
  cnExtracting = Classes.cnExtracting;
  cnExtracted = Classes.cnExtracted;
  cnDeleting = Classes.cnDeleting;
  cnRemoved = Classes.cnRemoved;

type
  TCollectionNotifyEvent<T> = procedure(ASender: TObject; const AItem: T; AAction: TCollectionNotification)
    of object;

  { TEnumerator }

  TEnumerator<T> = class abstract
  protected
    function DoGetCurrent: T; virtual; abstract;
    function DoMoveNext: boolean; virtual;
  public
    property Current: T read DoGetCurrent;
    function MoveNext: boolean;
  end;

  { TEnumerable }

  TEnumerable<T> = class abstract
  public type
    PT = ^T;
  protected
    function ToArrayImpl(ACount: SizeInt): TArray<T>; overload; // used by descendants
  protected
    function DoGetEnumerator: TEnumerator<T>; virtual; abstract;
  public
    function GetEnumerator: TEnumerator<T>; inline;
    function ToArray: TArray<T>; virtual; overload;
  end;

  { the storage shared by TList, TQueue and TStack. They come straight from TEnumerable<T>, as in Delphi: the FPC
    library put a TEnumerableWithPointers and a TCustomListWithPointers in between, with a pointer enumerator per
    class, and every unit that specializes a list stored all of them. Pointer enumeration is gone with them. }
  TCustomList<T> = class abstract(TEnumerable<T>)
  public type
    PT = ^T;
  protected
    type
      TArrayOfT = array of T;
  private
    FOnNotify: TCollectionNotifyEvent<T>;
    function GetCapacity: SizeInt; inline;
  protected
    FLength: SizeInt;
    FItems: TArrayOfT;
    class procedure RelocateOwned(const Source; var Dest; Bytes: SizeInt); static; inline;

    class function GrowCapacity(ACapacity: SizeInt): SizeInt; static; inline;
    function PrepareAddingItem: SizeInt; virtual;
    function PrepareAddingRange(ACount: SizeInt): SizeInt; virtual;
    procedure Notify(const AValue: T; ACollectionNotification: TCollectionNotification); virtual;
    function DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): T; virtual;
    procedure SetCapacity(AValue: SizeInt); virtual; abstract;
    function GetCount: SizeInt; virtual;
  public
    function ToArray: TArray<T>; override;

    property Count: SizeInt read GetCount;
    property Capacity: SizeInt read GetCapacity write SetCapacity;
    property List: TArrayOfT read FItems;
    property OnNotify: TCollectionNotifyEvent<T> read FOnNotify write FOnNotify;

    procedure TrimExcess; virtual; abstract;
  end;

  TCustomListEnumerator<T> = class abstract(TEnumerator<T>)
  protected
    FList: TCustomList<T>;
    FIndex: SizeInt;
    { the count the enumeration began with: a different count means items were added or removed }
    FStartLength: SizeInt;
    function DirectCurrent: T; inline;
    function DoMoveNext: boolean; override;
    function DoGetCurrent: T; override;
    function GetCurrent: T; virtual;
  public
    constructor Create(AList: TCustomList<T>);
  end;

  TList<T> = class(TCustomList<T>)
  private var
    FComparer: IComparer<T>;
    FUseDefaultComparer: Boolean;
  protected
    // bug #24287 - workaround for generics type name conflict (Identifier not found)
    // next bug workaround - for another error related to previous workaround
    // change order (method must be declared before TEnumerator declaration)
    function DoGetEnumerator: {System.Generics.Collections.}TEnumerator<T>; override;
  public
    // with this type declaration i found #24285, #24285
    type
      // bug workaround
      TEnumerator = class(TCustomListEnumerator<T>)
      public
        function MoveNext: boolean; reintroduce; inline;
        property Current: T read DirectCurrent;
      end;
      TEmptyFunc = reference to function (const L, R: T): Boolean;
      arrayofT = TArrayOfT;

    function GetEnumerator: TEnumerator; reintroduce;
  protected
    procedure SetCapacity(AValue: SizeInt); override;
    procedure SetCount(AValue: SizeInt);
    procedure InitializeList; virtual;
    procedure InternalInsert(AIndex: SizeInt; const AValue: T);
  private
    function TryInsertBorrowed(AIndex: SizeInt; const AValue: T): Boolean; noinline;
    procedure InsertFromStorage(AIndex: SizeInt; Value: Pointer; ElementSize: SizeUInt; ACount: SizeInt; SingleItem: Boolean);
    procedure OpenGap(AIndex, OldCount, ACount: SizeInt; InitializeGap: Boolean); inline;
    function GetItem(AIndex: SizeInt): T; inline;
    procedure SetItem(AIndex: SizeInt; const AValue: T); inline;
    class procedure SwapUnmanaged(var Left, Right: T); static; inline;
    class procedure SwapManaged(var Left, Right: T); static; inline;
    class procedure SwapOwned(var Left, Right: T); static; inline;
    { the one gate for every storage fast path: an exact TList<T> cannot
      have Notify overridden in a descendant, and without a subscriber
      the virtual Notify is an empty call - the elements may then be
      moved as raw storage instead of one-by-one }
    function DirectStorage: Boolean; inline;
    { noinline: a generic method's body is compiled in the USER's module
      with the user's -O switches, so without it -O3 auto-inline folds
      this arm back into Delete's caller frame - and with it the
      discarded-DoRemove-result temp pair this split exists to remove }
    procedure DeleteFallback(AIndex: SizeInt); noinline;
    { SortRaw's comparison: AContext points to the IComparer<T> }
    class function CompareRaw(AContext, ALeft, ARight: Pointer): Integer; static;
    { TComparer<T>.Default without TComparer<T>: specializing that class brought TComparer, TComparison and their
      method tables into every unit with a list of its own type }
    class function DefaultComparer: IComparer<T>; static;
  public
    constructor Create; overload;
    constructor Create(const AComparer: IComparer<T>); overload;
    constructor Create(ACollection: TList<T>); overload;
    constructor Create(ACollection: TEnumerable<T>); overload;
    constructor Create(aValues : Array of T); overload;
    destructor Destroy; override;

    function Add(const AValue: T): SizeInt; virtual;
    procedure AddRange(const AValues: array of T); virtual; overload;
    procedure AddRange(const AEnumerable: IEnumerable<T>); overload;
    procedure AddRange(AEnumerable: TEnumerable<T>); overload;
    procedure Insert(AIndex: SizeInt; const AValue: T); virtual;
    procedure InsertRange(AIndex: SizeInt; const AValues: array of T); virtual; overload;
    procedure InsertRange(AIndex: SizeInt; const AEnumerable: IEnumerable<T>); overload;
    procedure InsertRange(AIndex: SizeInt; const AEnumerable: TEnumerable<T>); overload;
    procedure Pack; overload;
    procedure Pack(const IsEmpty: TEmptyFunc); overload;

    function Remove(const AValue: T): SizeInt;
    function RemoveItem(const Value: T; Direction: TDirection): SizeInt;
    procedure Delete(AIndex: SizeInt); inline;
    procedure DeleteRange(AIndex, ACount: SizeInt);
    function ExtractIndex(const AIndex: SizeInt): T; overload;
    Function ExtractAt(const AIndex: SizeInt): T; inline;
    function Extract(const AValue: T): T; overload;

    procedure Exchange(AIndex1, AIndex2: SizeInt); virtual;
    procedure Move(AIndex, ANewIndex: SizeInt); virtual;

    function First: T; inline;
    function Last: T; inline;

    procedure Clear;

    function Contains(const AValue: T): Boolean; inline;
    function IndexOf(const AValue: T): SizeInt; virtual;
    function LastIndexOf(const AValue: T): SizeInt; virtual;

    procedure Reverse;

    procedure TrimExcess; override;

    procedure Sort; overload;
    procedure Sort(const AComparer: IComparer<T>); overload;
    function BinarySearch(const AItem: T; out AIndex: SizeInt): Boolean; overload;
    function BinarySearch(const AItem: T; out AIndex: SizeInt; const AComparer: IComparer<T>): Boolean; overload;
    function BinarySearch(const AItem: T; out AIndex: Integer): Boolean; overload;
    function BinarySearch(const AItem: T; out AIndex: Integer; const AComparer: IComparer<T>): Boolean; overload;

    property Count: SizeInt read FLength write SetCount;
    property Items[Index: SizeInt]: T read GetItem write SetItem; default;
  end;

  TCollectionSortStyle = (cssNone,cssUser,cssAuto);
  TCollectionSortStyles = Set of TCollectionSortStyle;

  TSortedList<T> = class(TList<T>)
  private
    FDuplicates: TDuplicates;
    FSortStyle: TCollectionSortStyle;
    function GetSorted: boolean;
    procedure SetSorted(AValue: boolean);
    procedure SetSortStyle(AValue: TCollectionSortStyle);
  protected
    procedure InitializeList; override;
  public
    function Add(const AValue: T): SizeInt; override; overload;
    procedure AddRange(const AValues: array of T); override; overload;
    procedure Insert(AIndex: SizeInt; const AValue: T); override;
    procedure Exchange(AIndex1, AIndex2: SizeInt); override;
    procedure Move(AIndex, ANewIndex: SizeInt); override;
    procedure InsertRange(AIndex: SizeInt; const AValues: array of T); override; overload;
    property Duplicates: TDuplicates read FDuplicates write FDuplicates;
    property Sorted: Boolean read GetSorted write SetSorted;
    property SortStyle: TCollectionSortStyle read FSortStyle write SetSortStyle;

    function ConsistencyCheck(ARaiseException: boolean = true): boolean; virtual;
  end;

  TThreadList<T> = class
  private
    FList: TList<T>;
    FLock: TRTLCriticalSection;
    FDuplicates: TDuplicates;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Add(const AValue: T);
    procedure Remove(const AValue: T);
    procedure Clear;

    function LockList: TList<T>;
    procedure UnlockList; inline;

    property Duplicates: TDuplicates read FDuplicates write FDuplicates;
  end;

  { A bounded FIFO. Call DoShutDown, join users, then destroy the queue. }
  TThreadedQueue<T> = class
  private
    FBuffer: array of T;
    FGuard: TRTLCriticalSection;
    FReadable, FWritable: PEventState;
    FReaders, FWriters: NativeInt;
    FHead, FCount: NativeInt;
    FPushed, FPopped: UInt64;
    FClosed: Boolean;
    FPushTimeout, FPopTimeout: Cardinal;
    function GetQueueSize: NativeInt;
    function GetShutDown: Boolean;
    function GetTotalItemsPushed: UInt64;
    function GetTotalItemsPopped: UInt64;
    function WaitReady(Event: PEventState; var Waiters: NativeInt; Timeout: Cardinal; Started: QWord): TWaitResult;
  public
    constructor Create(AQueueDepth: Integer = 10; PushTimeout: Cardinal = High(Cardinal);
      PopTimeout: Cardinal = High(Cardinal));
    destructor Destroy; override;
    procedure Grow(ADelta: NativeInt);
    function PushItem(const AItem: T): TWaitResult; overload;
    function PushItem(const AItem: T; out AQueueSize: NativeInt): TWaitResult; overload;
    function PopItem: T; overload;
    function PopItem(out AQueueSize: NativeInt): T; overload;
    function PopItem(out AQueueSize: NativeInt; var AItem: T): TWaitResult; overload;
    function PopItem(var AItem: T): TWaitResult; overload;
    function PushItem(const AItem: T; out AQueueSize: Integer): TWaitResult; overload;
    function PopItem(out AQueueSize: Integer): T; overload;
    function PopItem(out AQueueSize: Integer; var AItem: T): TWaitResult; overload;
    procedure DoShutDown;
    property QueueSize: NativeInt read GetQueueSize;
    property ShutDown: Boolean read GetShutDown;
    property TotalItemsPushed: UInt64 read GetTotalItemsPushed;
    property TotalItemsPopped: UInt64 read GetTotalItemsPopped;
  end;

  TQueue<T> = class(TCustomList<T>)
  protected
    function PrepareAddingItem: SizeInt; override;
  protected
    // bug #24287 - workaround for generics type name conflict (Identifier not found)
    // next bug workaround - for another error related to previous workaround
    // change order (function must be declared before TEnumerator declaration}
    function DoGetEnumerator: {System.Generics.Collections.}TEnumerator<T>; override;
  public
    type
      TEnumerator = class(TCustomListEnumerator<T>)
      private
        FStartLow: SizeInt;
      public
        constructor Create(AQueue: TQueue<T>);
        function MoveNext: boolean; reintroduce; inline;
        property Current: T read DirectCurrent;
      end;

    function GetEnumerator: TEnumerator; reintroduce;
  private
    FLow: SizeInt;
    procedure MoveToFront;
  protected
    procedure SetCapacity(AValue: SizeInt); override;
    function DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): T; override;
    function GetCount: SizeInt; override;
  public
    function ToArray: TArray<T>; override;
    constructor Create(ACollection: TEnumerable<T>); overload;
    destructor Destroy; override;
    procedure Enqueue(const AValue: T);
    function Dequeue: T;
    function Extract: T;
    function Peek: T; inline;
    procedure Clear;
    procedure TrimExcess; override;
  end;

  TStack<T> = class(TCustomList<T>)
  protected
  // bug #24287 - workaround for generics type name conflict (Identifier not found)
  // next bug workaround - for another error related to previous workaround
  // change order (function must be declared before TEnumerator declaration}
    function DoGetEnumerator: {System.Generics.Collections.}TEnumerator<T>; override;
  public
    type
      TEnumerator = class(TCustomListEnumerator<T>)
      public
        function MoveNext: boolean; reintroduce; inline;
        property Current: T read DirectCurrent;
      end;

    function GetEnumerator: TEnumerator; reintroduce;
  protected
    function DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): T; override;
    procedure SetCapacity(AValue: SizeInt); override;
  public
    constructor Create(ACollection: TEnumerable<T>); overload;
    destructor Destroy; override;
    procedure Clear;
    procedure Push(const AValue: T);
    function Pop: T; inline;
    function Peek: T; inline;
    function Extract: T; inline;
    procedure TrimExcess; override;
  end;

  TObjectList<T: class> = class(TList<T>)
  private
    FObjectsOwner: Boolean;
  protected
    procedure Notify(const AValue: T; ACollectionNotification: TCollectionNotification); override;
  public
    constructor Create(AOwnsObjects: Boolean = True); overload;
    constructor Create(const AComparer: IComparer<T>; AOwnsObjects: Boolean = True); overload;
    constructor Create(ACollection: TEnumerable<T>; AOwnsObjects: Boolean = True); overload;
    property OwnsObjects: Boolean read FObjectsOwner write FObjectsOwner;
  end;

  TObjectQueue<T: class> = class(TQueue<T>)
  private
    FObjectsOwner: Boolean;
  protected
    procedure Notify(const AValue: T; ACollectionNotification: TCollectionNotification); override;
  public
    constructor Create(AOwnsObjects: Boolean = True); overload;
    constructor Create(ACollection: TEnumerable<T>; AOwnsObjects: Boolean = True); overload;
    procedure Dequeue;
    property OwnsObjects: Boolean read FObjectsOwner write FObjectsOwner;
  end;

  TObjectStack<T: class> = class(TStack<T>)
  private
    FObjectsOwner: Boolean;
  protected
    procedure Notify(const AValue: T; ACollectionNotification: TCollectionNotification); override;
  public
    constructor Create(AOwnsObjects: Boolean = True); overload;
    constructor Create(ACollection: TEnumerable<T>; AOwnsObjects: Boolean = True); overload;
    function Pop: T;
    property OwnsObjects: Boolean read FObjectsOwner write FObjectsOwner;
  end;

  PObject = ^TObject;


{
    This file is part of the Free Pascal/NewPascal run time library.
    Copyright (c) 2014 by Maciej Izak (hnb)
    member of the NewPascal development team (http://newpascal.org)

    Copyright(c) 2004-2018 DaThoX

    It contains the generics collections library

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

    Acknowledgment

    Thanks to Sphere 10 Software (http://sphere10.com) for sponsoring
    many new types and major refactoring of entire library

    Thanks to mORMot (http://synopse.info) project for the best implementations
    of hashing functions like crc32c and xxHash32 :)

 **********************************************************************}

{$WARNINGS OFF}
type
  TEmptyRecord = record // special record for Dictionary TValue (Dictionary as Set)
  end;

  { TPair }

  TPair<TKey, TValue> = record
  public
    Key: TKey;
    Value: TValue;
    class function Create(AKey: TKey; AValue: TValue): TPair<TKey, TValue>; static;
  end;

  { The flat path's hash and equality, for the key kinds whose default comparer is plain equality of the value
    (strings: of the content). Shared by TDictionary and THashSet. }
  TFlatKey<TKey> = record
  public const
    InlineKinds = [tkInteger, tkInt64, tkQWord, tkEnumeration, tkBool,
      tkChar, tkWChar, tkClass, tkClassRef, tkPointer];
    Kinds = InlineKinds + [tkUString, tkAString];
  public
    class function IsFlatKind: Boolean; static; inline;
    class function Hash(const AKey: TKey): UInt32; static; inline;
    class function Same(const ALeft, ARight: TKey): Boolean; static; inline;
  end;

  { TDictionary }

  TDictionaryOwnerships = set of (doOwnsKeys, doOwnsValues);

  { One class, Delphi's shape. The FPC library's dictionary was six classes deep (TCustomDictionary, TOpenAddressing,
    two TOpenAddressingLP, TOpenAddressingLinearLP, TDictionary), each with its own enumerators and collections, and a
    unit that specializes a generic stores every class of it: 266 KB of ppu per dictionary, read by each unit that
    uses that one. Open addressing with linear probing; Remove closes the gap by moving the probe chain back, so there
    are no tombstones. The flat path (FFlat) looks up ordinal, pointer, class and string keys without the comparer's
    interface calls when the comparer is the default one. }
  TDictionary<TKey, TValue> = class(TEnumerable<TPair<TKey, TValue>>)
  public type
    TDictionaryPair = TPair<TKey, TValue>;
    PDictionaryPair = ^TDictionaryPair;
    PKey = ^TKey;
    PValue = ^TValue;
  private type
    PItem = ^TItem;
    TItem = record
      { the sign bit set: the slot is in use }
      Hash: UInt32;
      Pair: TPair<TKey, TValue>;
    end;
    TItemsArray = array of TItem;
    TKeyNotifyProc = procedure(const AKey: TKey; ACollectionNotification: TCollectionNotification) of object;
    TValueNotifyProc = procedure(const AValue: TValue; ACollectionNotification: TCollectionNotification) of object;
    TNotifyBase = TDictionary<TKey, TValue>;
  public type
    TPairEnumerator = class(TEnumerator<TPair<TKey, TValue>>)
    private
      FDictionary: TDictionary<TKey, TValue>;
      FIndex: SizeInt;
      FVersion: UInt32;
      function GetCurrent: TPair<TKey, TValue>; inline;
    protected
      function DoGetCurrent: TPair<TKey, TValue>; override;
      function DoMoveNext: Boolean; override;
    public
      constructor Create(ADictionary: TDictionary<TKey, TValue>);
      function MoveNext: Boolean; reintroduce; inline;
      property Current: TPair<TKey, TValue> read GetCurrent;
    end;

    TKeyEnumerator = class(TEnumerator<TKey>)
    private
      FDictionary: TDictionary<TKey, TValue>;
      FIndex: SizeInt;
      FVersion: UInt32;
      function GetCurrent: TKey; inline;
    protected
      function DoGetCurrent: TKey; override;
      function DoMoveNext: Boolean; override;
    public
      constructor Create(ADictionary: TDictionary<TKey, TValue>);
      function MoveNext: Boolean; reintroduce; inline;
      property Current: TKey read GetCurrent;
    end;

    TValueEnumerator = class(TEnumerator<TValue>)
    private
      FDictionary: TDictionary<TKey, TValue>;
      FIndex: SizeInt;
      FVersion: UInt32;
      function GetCurrent: TValue; inline;
    protected
      function DoGetCurrent: TValue; override;
      function DoMoveNext: Boolean; override;
    public
      constructor Create(ADictionary: TDictionary<TKey, TValue>);
      function MoveNext: Boolean; reintroduce; inline;
      property Current: TValue read GetCurrent;
    end;

    TKeyCollection = class(TEnumerable<TKey>)
    private
      FDictionary: TDictionary<TKey, TValue>;
      function GetCount: SizeInt; inline;
    protected
      function DoGetEnumerator: TEnumerator<TKey>; override;
      public
      constructor Create(ADictionary: TDictionary<TKey, TValue>);
      function GetEnumerator: TKeyEnumerator; reintroduce; inline;
      function ToArray: TArray<TKey>; override; final;
      property Count: SizeInt read GetCount;
    end;

    TValueCollection = class(TEnumerable<TValue>)
    private
      FDictionary: TDictionary<TKey, TValue>;
      function GetCount: SizeInt; inline;
    protected
      function DoGetEnumerator: TEnumerator<TValue>; override;
      public
      constructor Create(ADictionary: TDictionary<TKey, TValue>);
      function GetEnumerator: TValueEnumerator; reintroduce; inline;
      function ToArray: TArray<TValue>; override; final;
      property Count: SizeInt read GetCount;
    end;
  private const
    { Key kinds whose flat hash and compare are a few instructions of their
      own: TryGetValue and ContainsKey paste the whole flat path into the
      caller.  A string's hash and compare are calls anyway, so its pasted
      probe loop saves one call and lengthens every caller; strings and the
      kinds of the comparer path look up through FindKey. }
    FlatInlineKinds = [tkInteger, tkInt64, tkQWord, tkEnumeration, tkBool,
      tkChar, tkWChar, tkClass, tkClassRef, tkPointer];
    { every kind the flat path serves: FFlat is False for any other key, so
      a method tests the kind first - a constant once the specialization
      is type checked - and the flat path is not even compiled for a record,
      a float, a Variant or an interface key }
    FlatKinds = FlatInlineKinds + [tkUString, tkAString];
  private class var
    { Cache only the built-in factory's static comparer. Each copy of a
      specialization in another unit may initialize its own pointer. }
    FDefaultComparer: Pointer;
  private
    FItems: TItemsArray;
    FItemsLength: SizeInt;
    FItemsThreshold: SizeInt;
    { changes with every add, remove, clear and rebuild: the enumerators compare it }
    FVersion: UInt32;
    FEqualityComparer: IEqualityComparer<TKey>;
    FKeys: TKeyCollection;
    FValues: TValueCollection;
    FOnKeyNotify: TCollectionNotifyEvent<TKey>;
    FOnValueNotify: TCollectionNotifyEvent<TValue>;
    { Notifications have an effect only when a handler is assigned, a
      descendant overrides KeyNotify/ValueNotify (TObjectDictionary) or both;
      FNotify caches that, so the hot paths skip the two virtual calls per
      operation that a plain TDictionary otherwise pays for nothing. }
    FNotify: Boolean;
    FNotifyOverride: Boolean;
    { Flat path: with the default equality comparer and a key kind whose
      equality is known at compile time (GetTypeKind folds at
      specialization), the lookup is one straight function - hash, probe
      loop, compare - without the interface calls into the comparer.
      Strings keep the factory hash of their content; ordinals and pointers
      are mixed by FlatHash, see there.  A custom comparer, a record or a
      float key take the comparer path. }
    FFlat: Boolean;
    function FlatFindForHash(const AItems: TItemsArray; const AKey: TKey; AHash: UInt32): SizeInt; inline;
    function FlatFind(const AItems: TItemsArray; const AKey: TKey; out AHash: UInt32): SizeInt; inline;
    { the comparer path }
    function ComparerFindForHash(const AItems: TItemsArray; const AKey: TKey; AHash: UInt32): SizeInt;
    function ComparerFind(const AKey: TKey; out AHash: UInt32): SizeInt;
    { either path: the slot of AKey, or not the slot to put it in (-1 for an empty table).  The inline
      lookups (TryGetValue, ContainsKey, Items) branch themselves: through Find the flat probe sits one
      inline level deeper and the compiler leaves it a call }
    function Find(const AKey: TKey; out AHash: UInt32): SizeInt; inline;
    function FindForHash(const AItems: TItemsArray; const AKey: TKey; AHash: UInt32): SizeInt; inline;
    { the lookup behind one direct call; noinline because a generic method
      compiles in the user's module under the user's -O3 auto-inline, and
      this one exists to stay a call }
    function FindKey(const AKey: TKey): SizeInt; noinline;
    procedure UpdateNotify; inline;
    procedure SetOnKeyNotify(const AValue: TCollectionNotifyEvent<TKey>);
    procedure SetOnValueNotify(const AValue: TCollectionNotifyEvent<TValue>);
    procedure PairNotify(const APair: TDictionaryPair; ACollectionNotification: TCollectionNotification); inline;
    procedure SetValue(var AValue: TValue; const ANewValue: TValue);
    procedure UpdateItemsThreshold(ASize: SizeInt);
    function PrepareAddingItem: Boolean;
    procedure Rehash(ASizePow2: SizeInt);
    { add at ABucketIndex (Find's result, negative: not the free slot), after growing the table if it is full }
    function DoAdd(const AKey: TKey; const AValue: TValue; AHash: UInt32; ABucketIndex: SizeInt): SizeInt;
    function DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): TValue;
    function ContainsOrdinalValue(const AValue: TValue; const AEqualityComparer: IEqualityComparer<TValue>): Integer;
    function GetItem(const AKey: TKey): TValue; inline;
    procedure SetItem(const AKey: TKey; const AValue: TValue); inline;
    function GetKeys: TKeyCollection;
    function GetValues: TValueCollection;
    function GetCapacity: SizeInt; inline;
    procedure SetCapacity(ACapacity: SizeInt);
    function GetIsEmpty: Boolean; inline;
    { "key not found" with the key's text: out of line, so the inlined lookups carry no managed locals (the key as an
      Rtti.TValue) to set up and finalize on every call }
    class procedure KeyNotFound(const AKey: TKey); static;
  protected
    function DoGetEnumerator: TEnumerator<TPair<TKey, TValue>>; override;
    procedure KeyNotify(const AKey: TKey; ACollectionNotification: TCollectionNotification); virtual;
    procedure ValueNotify(const AValue: TValue; ACollectionNotification: TCollectionNotification); virtual;
  public
    constructor Create; overload;
    constructor Create(ACapacity: SizeInt); overload;
    constructor Create(const AComparer: IEqualityComparer<TKey>); overload;
    constructor Create(ACapacity: SizeInt; const AComparer: IEqualityComparer<TKey>); overload;
    { the copy constructors merge their source like Delphi's: a repeated key keeps the last value instead of raising }
    constructor Create(const ACollection: TEnumerable<TPair<TKey, TValue>>); overload;
    constructor Create(const ACollection: TEnumerable<TPair<TKey, TValue>>; const AComparer: IEqualityComparer<TKey>); overload;
    constructor Create(const AItems: array of TPair<TKey, TValue>); overload;
    constructor Create(const AItems: array of TPair<TKey, TValue>; const AComparer: IEqualityComparer<TKey>); overload;
    destructor Destroy; override;

    procedure Add(const AKey: TKey; const AValue: TValue); overload;
    procedure Add(const APair: TPair<TKey, TValue>); overload; inline;
    procedure AddOrSetValue(const AKey: TKey; const AValue: TValue);
    function TryAdd(const AKey: TKey; const AValue: TValue): Boolean;
    procedure Remove(const AKey: TKey);
    function ExtractPair(const AKey: TKey): TPair<TKey, TValue>;
    procedure Clear;
    procedure TrimExcess;
    function TryGetValue(const AKey: TKey; out AValue: TValue): Boolean; inline;
    function ContainsKey(const AKey: TKey): Boolean; inline;
    function ContainsValue(const AValue: TValue): Boolean; overload;
    function ContainsValue(const AValue: TValue; const AEqualityComparer: IEqualityComparer<TValue>): Boolean; overload;
    function ToArray: TArray<TPair<TKey, TValue>>; override; final;
    function GetEnumerator: TPairEnumerator; reintroduce; inline;

    property Items[const AKey: TKey]: TValue read GetItem write SetItem; default;
    property Count: SizeInt read FItemsLength;
    property IsEmpty: Boolean read GetIsEmpty;
    { the slots: Create(N) holds N items without growing, as in Delphi }
    property Capacity: SizeInt read GetCapacity write SetCapacity;
    property Keys: TKeyCollection read GetKeys;
    property Values: TValueCollection read GetValues;
    property Flat: Boolean read FFlat;
    property OnKeyNotify: TCollectionNotifyEvent<TKey> read FOnKeyNotify write SetOnKeyNotify;
    property OnValueNotify: TCollectionNotifyEvent<TValue> read FOnValueNotify write SetOnValueNotify;
  end;

  TObjectDictionary<TKey, TValue> = class(TDictionary<TKey, TValue>)
  private
    FOwnerships: TDictionaryOwnerships;
  protected
    procedure KeyNotify(const AKey: TKey; ACollectionNotification: TCollectionNotification); override;
    procedure ValueNotify(const AValue: TValue; ACollectionNotification: TCollectionNotification); override;
  public
    constructor Create(AOwnerships: TDictionaryOwnerships); overload;
    constructor Create(AOwnerships: TDictionaryOwnerships; ACapacity: SizeInt); overload;
    constructor Create(AOwnerships: TDictionaryOwnerships; const AComparer: IEqualityComparer<TKey>); overload;
    constructor Create(AOwnerships: TDictionaryOwnerships; ACapacity: SizeInt;
      const AComparer: IEqualityComparer<TKey>); overload;
  end;



  { THashSet<T> }

  { Delphi's shape: straight from TEnumerable<T>, a table of its own (the dictionary's: open addressing, linear
    probing, Remove moves the probe chain back). The FPC library's set was a TCustomSet over a TDictionary<T,
    TEmptyRecord> with pointer enumerators, and its set operations built a TList<PT>: 421 KB of ppu per set. }
  THashSet<T> = class(TEnumerable<T>)
  private type
    PItem = ^TItem;
    TItem = record
      { the sign bit set: the slot is in use }
      Hash: UInt32;
      Item: T;
    end;
    TItemsArray = array of TItem;
  public type
    THashSetEnumerator = class(TEnumerator<T>)
    private
      FSet: THashSet<T>;
      FIndex: SizeInt;
      FVersion: UInt32;
      function GetCurrent: T; inline;
    protected
      function DoGetCurrent: T; override;
      function DoMoveNext: Boolean; override;
    public
      constructor Create(ASet: THashSet<T>);
      function MoveNext: Boolean; reintroduce; inline;
      property Current: T read GetCurrent;
    end;
  private class var
    { the built-in factory's static comparer, as in TDictionary }
    FDefaultComparer: Pointer;
  private
    FItems: TItemsArray;
    FCount: SizeInt;
    FThreshold: SizeInt;
    { as TDictionary.FVersion }
    FVersion: UInt32;
    FComparer: IEqualityComparer<T>;
    FOnNotify: TCollectionNotifyEvent<T>;
    { the default comparer and a key kind TFlatKey serves: hash and compare without the comparer's interface calls }
    FFlat: Boolean;
    function FindForHash(const AItems: TItemsArray; const AValue: T; AHash: UInt32): SizeInt;
    { the slot of AValue, or not the slot to put it in (-1 for an empty table) }
    function Find(const AValue: T; out AHash: UInt32): SizeInt;
    procedure Rehash(ASizePow2: SizeInt);
    procedure UpdateThreshold(ASize: SizeInt);
    procedure DoRemove(AIndex: SizeInt; AAction: TCollectionNotification);
    function GetCapacity: SizeInt; inline;
    procedure SetCapacity(AValue: SizeInt);
  protected
    function DoGetEnumerator: TEnumerator<T>; override;
    procedure Notify(const AItem: T; AAction: TCollectionNotification); virtual;
  public
    constructor Create; overload;
    constructor Create(const AComparer: IEqualityComparer<T>); overload;
    constructor Create(ACollection: TEnumerable<T>); overload;
    constructor Create(ACollection: TEnumerable<T>; const AComparer: IEqualityComparer<T>); overload;
    destructor Destroy; override;

    { False: the set held AValue already }
    function Add(const AValue: T): Boolean;
    { True when every value was new }
    function AddRange(const AValues: array of T): Boolean; overload;
    function AddRange(const AEnumerable: IEnumerable<T>): Boolean; overload;
    function AddRange(AEnumerable: TEnumerable<T>): Boolean; overload;
    function Remove(const AValue: T): Boolean;
    { the value taken out, Default(T) when the set did not hold it }
    function Extract(const AValue: T): T;
    procedure Clear;
    function Contains(const AValue: T): Boolean; inline;

    procedure UnionWith(AOther: TEnumerable<T>);
    procedure IntersectWith(AOther: THashSet<T>);
    procedure ExceptWith(AOther: TEnumerable<T>);
    procedure SymmetricExceptWith(AOther: TEnumerable<T>);

    procedure TrimExcess;
    function ToArray: TArray<T>; override; final;
    function GetEnumerator: THashSetEnumerator; reintroduce; inline;

    property Count: SizeInt read FCount;
    property Capacity: SizeInt read GetCapacity write SetCapacity;
    property OnNotify: TCollectionNotifyEvent<T> read FOnNotify write FOnNotify;
  end;

function InCircularRange(ABottom, AItem, ATop: SizeInt): Boolean;
procedure ErrorArgumentOutOfRange; overload;
procedure ErrorArgumentOutOfRange(aIndex, aMaxIndex: SizeInt; aListObj: TObject); overload;
procedure ErrorArgumentOutOfRange(aIndex, aMaxIndex: SizeInt); overload;

{ Proven-span gate (C-001): sign and origin first, then the count against
  the remainder - Index+Count is never computed, so negative or overflowing
  operands cannot cancel each other out. Index=Total with Count=0 is a
  valid empty slice, matching the measured DCC64 boundary. Declared in the
  interface because generic method bodies are specialized in other units. }
procedure CheckArraySlice(AIndex, ACount, ATotal: SizeInt); inline;

var
  EmptyRecord: TEmptyRecord;

{ bulk refcount bump for a run of managed elements; strings take the
  flattened loop with a hoisted multithread gate.  Declared in the
  interface because generic method bodies are specialized in other
  units and may only reference interface-visible symbols }
procedure fpc_addref_array(data, typeinfo: Pointer; count: SizeInt); external name 'FPC_ADDREF_ARRAY';

type
  { The specializations most code uses, made once here: a unit specializing one of them takes this unit's
    (the compiler looks in the generic's unit first, MoonCompiler doc/GENERIC_SHARING.md "Reuse while compiling")
    instead of generating its methods again. Chosen by counting the platform's sources (2026-12-07). Only the
    specializations matter: the names are not meant to be used. }
  TCommonSpecializations = record
  public type
    TStringList = TList<string>;
    TIntegerList = TList<Integer>;
    TStringStringMap = TDictionary<string, string>;
    TStringBooleanMap = TDictionary<string, Boolean>;
    TStringIntegerMap = TDictionary<string, Integer>;
    TIntegerIntegerMap = TDictionary<Integer, Integer>;
    TIntegerStringMap = TDictionary<Integer, string>;
  end;

{ raised by an enumerator whose collection was changed since the enumeration began (an item added or removed, the
  table rebuilt): the loop would skip items, see some twice or read freed storage. Replacing an item's value in
  place is allowed. Not for direct use. }
procedure RaiseCollectionChanged; noinline;

implementation

resourcestring
  SCollectionChangedDuringEnumeration = 'The collection was changed while it was being enumerated';

procedure RaiseCollectionChanged;
begin
  raise EInvalidOperation.CreateRes(@SCollectionChangedDuringEnumeration);
end;

{$REGION 'SortRaw'}

procedure SwapRaw(ALeft, ARight: PByte; AWidth: SizeInt); inline;
var
  LWide: QWord;
  LCardinal: Cardinal;
  LByte: Byte;
  LOffset: SizeInt;
begin
  case AWidth of
    4:
      begin
        LCardinal := PCardinal(ALeft)^;
        PCardinal(ALeft)^ := PCardinal(ARight)^;
        PCardinal(ARight)^ := LCardinal;
      end;
    8:
      begin
        LWide := PQWord(ALeft)^;
        PQWord(ALeft)^ := PQWord(ARight)^;
        PQWord(ARight)^ := LWide;
      end;
  else
    LOffset := 0;
    while LOffset + 8 <= AWidth do
    begin
      LWide := PQWord(ALeft + LOffset)^;
      PQWord(ALeft + LOffset)^ := PQWord(ARight + LOffset)^;
      PQWord(ARight + LOffset)^ := LWide;
      Inc(LOffset, 8);
    end;
    while LOffset < AWidth do
    begin
      LByte := ALeft[LOffset];
      ALeft[LOffset] := ARight[LOffset];
      ARight[LOffset] := LByte;
      Inc(LOffset);
    end;
  end;
end;

procedure HeapSortRaw(ABase: PByte; ACount, AWidth: SizeInt; ACompare: TRawItemCompare; AContext: Pointer);

  procedure SiftDown(ARoot, ALimit: SizeInt);
  var
    LChild: SizeInt;
  begin
    repeat
      LChild := 2 * ARoot + 1;
      if LChild >= ALimit then
        Exit;
      if (LChild + 1 < ALimit) and
          (ACompare(AContext, ABase + LChild * AWidth, ABase + (LChild + 1) * AWidth) < 0) then
        Inc(LChild);
      if ACompare(AContext, ABase + ARoot * AWidth, ABase + LChild * AWidth) >= 0 then
        Exit;
      SwapRaw(ABase + ARoot * AWidth, ABase + LChild * AWidth, AWidth);
      ARoot := LChild;
    until False;
  end;

var
  LIndex: SizeInt;
begin
  for LIndex := (ACount - 2) div 2 downto 0 do
    SiftDown(LIndex, ACount);
  for LIndex := ACount - 1 downto 1 do
  begin
    SwapRaw(ABase, ABase + LIndex * AWidth, AWidth);
    SiftDown(0, LIndex);
  end;
end;

procedure SortRawRange(ABase: PByte; ACount, AWidth: SizeInt; ACompare: TRawItemCompare; AContext: Pointer;
  ADepth: SizeInt; APivot: PByte);
const
  INSERTION_SORT_THRESHOLD = 12;
var
  LLeft, LRight, LIndex: SizeInt;
  LFirst, LMiddle, LLast: PByte;
begin
  while ACount > INSERTION_SORT_THRESHOLD do
  begin
    if ADepth = 0 then
    begin
      HeapSortRaw(ABase, ACount, AWidth, ACompare, AContext);
      Exit;
    end;
    Dec(ADepth);

    { median of three, ordered in place; the pivot is a byte copy used only to compare - the item itself stays in the
      array, which keeps the scans below inside the range }
    LFirst := ABase;
    LMiddle := ABase + (ACount shr 1) * AWidth;
    LLast := ABase + (ACount - 1) * AWidth;
    if ACompare(AContext, LMiddle, LFirst) < 0 then
      SwapRaw(LMiddle, LFirst, AWidth);
    if ACompare(AContext, LLast, LMiddle) < 0 then
    begin
      SwapRaw(LLast, LMiddle, AWidth);
      if ACompare(AContext, LMiddle, LFirst) < 0 then
        SwapRaw(LMiddle, LFirst, AWidth);
    end;
    System.Move(LMiddle^, APivot^, AWidth);

    LLeft := 0;
    LRight := ACount - 1;
    repeat
      while ACompare(AContext, ABase + LLeft * AWidth, APivot) < 0 do
        Inc(LLeft);
      while ACompare(AContext, APivot, ABase + LRight * AWidth) < 0 do
        Dec(LRight);
      if LLeft <= LRight then
      begin
        if LLeft <> LRight then
          SwapRaw(ABase + LLeft * AWidth, ABase + LRight * AWidth, AWidth);
        Inc(LLeft);
        Dec(LRight);
      end;
    until LLeft > LRight;

    { [0 .. LRight], [LLeft .. ACount - 1]: recurse into the smaller part, loop on the larger }
    if ACount - LLeft <= LRight then
    begin
      SortRawRange(ABase + LLeft * AWidth, ACount - LLeft, AWidth, ACompare, AContext, ADepth, APivot);
      ACount := LRight + 1;
    end
    else
    begin
      SortRawRange(ABase, LRight + 1, AWidth, ACompare, AContext, ADepth, APivot);
      ABase := ABase + LLeft * AWidth;
      ACount := ACount - LLeft;
    end;
  end;

  for LIndex := 1 to ACount - 1 do
  begin
    LRight := LIndex;
    while (LRight > 0) and
        (ACompare(AContext, ABase + (LRight - 1) * AWidth, ABase + LRight * AWidth) > 0) do
    begin
      SwapRaw(ABase + (LRight - 1) * AWidth, ABase + LRight * AWidth, AWidth);
      Dec(LRight);
    end;
  end;
end;

procedure SortRaw(AValues: Pointer; ACount, AWidth: SizeInt; ACompare: TRawItemCompare; AContext: Pointer);
var
  LPivot: array[0..63] of Byte;
  LHeapPivot: Pointer;
begin
  if ACount <= 1 then
    Exit;
  if AWidth <= SizeOf(LPivot) then
    SortRawRange(AValues, ACount, AWidth, ACompare, AContext, 2 * BsrQWord(QWord(ACount)), @LPivot[0])
  else
  begin
    GetMem(LHeapPivot, AWidth);
    try
      SortRawRange(AValues, ACount, AWidth, ACompare, AContext, 2 * BsrQWord(QWord(ACount)), LHeapPivot);
    finally
      FreeMem(LHeapPivot);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'SortOrdinals'}

type
  { introsort with the element type's own < : median of three, insertion sort under 24, heap sort past the depth
    limit (no quadratic case) }
  TOrdinalSort<E> = record
  type
    PE = ^E;
    class procedure InsertionSort(AFirst: PE; ACount: SizeInt); static;
    class procedure HeapSort(AFirst: PE; ACount: SizeInt); static;
    class procedure Sort(AFirst: PE; ACount: SizeInt; ADepth: Integer); static;
  end;

class procedure TOrdinalSort<E>.InsertionSort(AFirst: PE; ACount: SizeInt);
var
  Index, Back: SizeInt;
  Item: E;
begin
  for Index := 1 to ACount - 1 do
  begin
    Item := AFirst[Index];
    Back := Index - 1;
    while (Back >= 0) and (Item < AFirst[Back]) do
    begin
      AFirst[Back + 1] := AFirst[Back];
      Dec(Back);
    end;
    AFirst[Back + 1] := Item;
  end;
end;

class procedure TOrdinalSort<E>.HeapSort(AFirst: PE; ACount: SizeInt);

  procedure SiftDown(ARoot, AEnd: SizeInt);
  var
    Child: SizeInt;
    Item: E;
  begin
    Item := AFirst[ARoot];
    repeat
      Child := 2 * ARoot + 1;
      if Child >= AEnd then
        Break;
      if (Child + 1 < AEnd) and (AFirst[Child] < AFirst[Child + 1]) then
        Inc(Child);
      if not (Item < AFirst[Child]) then
        Break;
      AFirst[ARoot] := AFirst[Child];
      ARoot := Child;
    until False;
    AFirst[ARoot] := Item;
  end;

var
  Index: SizeInt;
  Item: E;
begin
  for Index := ACount div 2 - 1 downto 0 do
    SiftDown(Index, ACount);
  for Index := ACount - 1 downto 1 do
  begin
    Item := AFirst[0];
    AFirst[0] := AFirst[Index];
    AFirst[Index] := Item;
    SiftDown(0, Index);
  end;
end;

class procedure TOrdinalSort<E>.Sort(AFirst: PE; ACount: SizeInt; ADepth: Integer);
var
  Left, Right: SizeInt;
  Pivot, Item: E;
  Low, Middle, High: E;
begin
  while ACount > 24 do
  begin
    if ADepth = 0 then
    begin
      HeapSort(AFirst, ACount);
      Exit;
    end;
    Dec(ADepth);

    { the median of the first, middle and last }
    Low := AFirst[0];
    Middle := AFirst[ACount div 2];
    High := AFirst[ACount - 1];
    if Middle < Low then
    begin
      Item := Low;
      Low := Middle;
      Middle := Item;
    end;
    if High < Middle then
    begin
      Middle := High;
      if Middle < Low then
        Middle := Low;
    end;
    Pivot := Middle;

    { Hoare's partition }
    Left := 0;
    Right := ACount - 1;
    repeat
      while AFirst[Left] < Pivot do
        Inc(Left);
      while Pivot < AFirst[Right] do
        Dec(Right);
      if Left <= Right then
      begin
        Item := AFirst[Left];
        AFirst[Left] := AFirst[Right];
        AFirst[Right] := Item;
        Inc(Left);
        Dec(Right);
      end;
    until Left > Right;

    { the smaller side by recursion, the larger by the loop: the stack stays logarithmic }
    if Right + 1 < ACount - Left then
    begin
      Sort(AFirst, Right + 1, ADepth);
      AFirst := @AFirst[Left];
      ACount := ACount - Left;
    end
    else
    begin
      Sort(@AFirst[Left], ACount - Left, ADepth);
      ACount := Right + 1;
    end;
  end;
  InsertionSort(AFirst, ACount);
end;

procedure SortOrdinals(AValues: Pointer; ACount: SizeInt; AWidth: Integer; ASigned: Boolean);
var
  Depth: Integer;
begin
  if ACount < 2 then
    Exit;
  Depth := 2 * BsrQWord(QWord(ACount));
  if AWidth = 8 then
    if ASigned then
      TOrdinalSort<Int64>.Sort(AValues, ACount, Depth)
    else
      TOrdinalSort<UInt64>.Sort(AValues, ACount, Depth)
  else
    if ASigned then
      TOrdinalSort<Int32>.Sort(AValues, ACount, Depth)
    else
      TOrdinalSort<UInt32>.Sort(AValues, ACount, Depth);
end;

{$ENDREGION}

procedure ErrorArgumentOutOfRange;

begin
  raise EArgumentOutOfRangeException.Create(SArgumentOutOfRange);
end;

procedure ErrorArgumentOutOfRange(aIndex, aMaxIndex: SizeInt; aListObj: TObject); overload;

begin
  raise EArgumentOutOfRangeException.Create(ListIndexErrorMsg(aIndex,aMaxIndex,aListObj));
end;

procedure ErrorArgumentOutOfRange(aIndex, aMaxIndex: SizeInt); overload;

begin
  raise EArgumentOutOfRangeException.Create(ListIndexErrorMsg(aIndex,aMaxIndex,''));
end;

procedure CheckArraySlice(AIndex, ACount, ATotal: SizeInt);
begin
  if (SizeUInt(AIndex)>SizeUInt(ATotal)) or
     (SizeUInt(ACount)>SizeUInt(ATotal-AIndex)) then
    ErrorArgumentOutOfRange;
end;

function InCircularRange(ABottom, AItem, ATop: SizeInt): Boolean;
begin
  Result :=
       (ABottom < AItem) and (AItem <= ATop )
    or (ATop < ABottom) and (AItem > ABottom)
    or (ATop < ABottom ) and (AItem <= ATop );
end;

{ TCustomArrayHelper<T> }

class function TCustomArrayHelper<T>.BinarySearch(const AValues: array of T; const AItem: T;
  out AFoundIndex: SizeInt; const AComparer: IComparer<T>): Boolean;
begin
  Result := BinarySearch(AValues, AItem, AFoundIndex, AComparer, Low(AValues), Length(AValues));
end;

class function TCustomArrayHelper<T>.BinarySearch(const AValues: array of T; const AItem: T;
  out AFoundIndex: SizeInt): Boolean;
begin
  Result := BinarySearch(AValues, AItem, AFoundIndex, TComparerBugHack.Default, Low(AValues), Length(AValues));
end;

class function TCustomArrayHelper<T>.BinarySearch(const AValues: array of T; const AItem: T;
  out ASearchResult: TBinarySearchResult; const AComparer: IComparer<T>): Boolean;
begin
  Result := BinarySearch(AValues, AItem, ASearchResult, AComparer, Low(AValues), Length(AValues));
end;

class function TCustomArrayHelper<T>.BinarySearch(const AValues: array of T; const AItem: T;
  out ASearchResult: TBinarySearchResult): Boolean;
begin
  Result := BinarySearch(AValues, AItem, ASearchResult, TComparerBugHack.Default, Low(AValues), Length(AValues));
end;

class procedure TCustomArrayHelper<T>.Sort(var AValues: array of T);
begin
  QuickSort(AValues, Low(AValues), High(AValues), TComparerBugHack.Default);
end;

class procedure TCustomArrayHelper<T>.Sort(var AValues: array of T;
  const AComparer: IComparer<T>);
begin
  QuickSort(AValues, Low(AValues), High(AValues), AComparer);
end;

class procedure TCustomArrayHelper<T>.Sort(var AValues: array of T;
  const AComparer: IComparer<T>; AIndex, ACount: SizeInt);
begin
  { validate before the trivial-count exit: a negative count is an error,
    not an empty sort (measured DCC64) }
  CheckArraySlice(AIndex,ACount,Length(AValues));
  if ACount <= 1 then
    Exit;
  { safe after the slice proof: AIndex+ACount <= Length }
  QuickSort(AValues, AIndex, Pred(AIndex + ACount), AComparer);
end;

class procedure TArray.Sort<T>(var AValues: array of T);
begin
  TArrayHelper<T>.Sort(AValues);
end;

class procedure TArray.Sort<T>(var AValues: array of T;
  const AComparer: IComparer<T>);
begin
  TArrayHelper<T>.Sort(AValues, AComparer);
end;

class procedure TArray.Sort<T>(var AValues: array of T;
  const AComparer: IComparer<T>; AIndex, ACount: SizeInt);
begin
  TArrayHelper<T>.Sort(AValues, AComparer, AIndex, ACount);
end;

class function TArray.BinarySearch<T>(const AValues: array of T;
  const AItem: T; out AFoundIndex: SizeInt; const AComparer: IComparer<T>;
  AIndex, ACount: SizeInt): Boolean;
begin
  Result := TArrayHelper<T>.BinarySearch(AValues, AItem, AFoundIndex,
    AComparer, AIndex, ACount);
end;

class function TArray.BinarySearch<T>(const AValues: array of T;
  const AItem: T; out AFoundIndex: SizeInt;
  const AComparer: IComparer<T>): Boolean;
begin
  Result := TArrayHelper<T>.BinarySearch(AValues, AItem, AFoundIndex,
    AComparer);
end;

class function TArray.BinarySearch<T>(const AValues: array of T;
  const AItem: T; out AFoundIndex: SizeInt): Boolean;
begin
  Result := TArrayHelper<T>.BinarySearch(AValues, AItem, AFoundIndex);
end;

class function TArray.BinarySearch<T>(const AValues: array of T;
  const AItem: T; out AFoundIndex: Integer; const AComparer: IComparer<T>;
  AIndex, ACount: Integer): Boolean;
var
  NativeIndex: SizeInt;
begin
  Result := TArrayHelper<T>.BinarySearch(AValues, AItem, NativeIndex,
    AComparer, AIndex, ACount);
  AFoundIndex := Integer(NativeIndex);
end;

class function TArray.BinarySearch<T>(const AValues: array of T;
  const AItem: T; out AFoundIndex: Integer;
  const AComparer: IComparer<T>): Boolean;
var
  NativeIndex: SizeInt;
begin
  Result := TArrayHelper<T>.BinarySearch(AValues, AItem, NativeIndex,
    AComparer);
  AFoundIndex := Integer(NativeIndex);
end;

class function TArray.BinarySearch<T>(const AValues: array of T;
  const AItem: T; out AFoundIndex: Integer): Boolean;
var
  NativeIndex: SizeInt;
begin
  Result := TArrayHelper<T>.BinarySearch(AValues, AItem, NativeIndex);
  AFoundIndex := Integer(NativeIndex);
end;

class function TArray.IndexOf<T>(const AValues: array of T; const AItem: T): SizeInt;
begin
  Result := IndexOf<T>(AValues, AItem, TComparer<T>.Default);
end;

class function TArray.IndexOf<T>(const AValues: array of T; const AItem: T;
  const AComparer: IComparer<T>): SizeInt;
var
  I: SizeInt;
begin
  for I := 0 to High(AValues) do
    if AComparer.Compare(AValues[I], AItem) = 0 then
      Exit(I);
  Result := -1;
end;

class function TArray.LastIndexOf<T>(const AValues: array of T; const AItem: T): SizeInt;
begin
  Result := LastIndexOf<T>(AValues, AItem, TComparer<T>.Default);
end;

class function TArray.LastIndexOf<T>(const AValues: array of T; const AItem: T;
  const AComparer: IComparer<T>): SizeInt;
var
  I: SizeInt;
begin
  for I := High(AValues) downto 0 do
    if AComparer.Compare(AValues[I], AItem) = 0 then
      Exit(I);
  Result := -1;
end;

class function TArray.Contains<T>(const AValues: array of T; const AItem: T): Boolean;
begin
  Result := IndexOf<T>(AValues, AItem) >= 0;
end;

class function TArray.Contains<T>(const AValues: array of T; const AItem: T;
  const AComparer: IComparer<T>): Boolean;
begin
  Result := IndexOf<T>(AValues, AItem, AComparer) >= 0;
end;

class procedure TArray.Copy<T>(const ASource: array of T;
  var ADestination: array of T; ASourceIndex, ADestIndex,
  ACount: NativeInt);
begin
  TArrayHelper<T>.Copy(ASource, ADestination, ASourceIndex, ADestIndex,
    ACount);
end;

class procedure TArray.Copy<T>(const ASource: array of T;
  var ADestination: array of T; ACount: NativeInt);
begin
  TArrayHelper<T>.Copy(ASource, ADestination, ACount);
end;

class procedure TCustomList<T>.RelocateOwned(const Source; var Dest; Bytes: SizeInt);
begin
  if System.HasWeakRef(T) then
    System.WeakMoveOwned(Source,Dest,Bytes)
  else
    System.Move(Source,Dest,Bytes);
end;

{ TArrayHelper<T> }

class procedure TArrayHelper<T>.QSort(p: PT; n, reasonable: SizeUint; const cmp: IComparer<T>);
const
  INSERTION_SORT_THRESHOLD = 10;
var
  L, R: SizeInt;
  pivot, temp: T;
begin
  Prefetch(p);

  while (n > INSERTION_SORT_THRESHOLD) and (reasonable > 0) do
  begin
    { If 'reasonable' reaches zero, the algorithm changes to heapsort }
    Dec(reasonable);
    pivot := Median(p, n, cmp)^;

    R := 0;
    L := n - 1;
    repeat
      while cmp.Compare((p + R)^, pivot) < 0 do
        inc(R);
      while cmp.Compare(pivot, (p + L)^) < 0 do
        dec(L);
      if R <= L then
      begin
        temp := (p + R)^; (p + R)^ := (p + L)^; (p + L)^ := temp;
        inc(R);
        dec(L);
      end;
    until R > L;

    { [0 .. L], [R .. n - 1]. Possible edge cases are L = -1 or R = n. Recurse into the smaller half. }
    if n - R <= L then
    begin
      QSort(p + R, n - R, reasonable, cmp);
      n := L + 1;
    end else
    begin
      QSort(p, L + 1, reasonable, cmp);
      p := p + R;
      n := n - R;
    end;
  end;

  { When the partition is small, switch to insertion sort }
  if (n <= INSERTION_SORT_THRESHOLD) then
  begin
    L := 1;
    while L < n do
    begin
      pivot := (P + L)^;
      R := L - 1;
      while (R >= 0) and (cmp.compare((p + R)^, pivot) > 0) do
        begin
          (p + (R + 1))^ := (p + R)^;
          Dec(R);
        end;

      (p + (R + 1))^ := pivot;
      Inc(L);
    end;
  end else
    HeapSort(p, n, cmp);
end;

class function TArrayHelper<T>.Median(p: PT; n: SizeUint; const cmp: IComparer<T>): PT;
var
  a, b, c, temp: PT;
begin
  a := p;
  b := p + n div 2;
  c := p + (n - 1);
  if cmp.Compare(b^, a^) < 0 then begin temp := a; a := b; b := temp; end;
  if cmp.Compare(c^, b^) < 0 then begin temp := b; b := c; c := temp; end;
  if cmp.Compare(b^, a^) < 0 then result := a else result := b;
end;

class procedure TArrayHelper<T>.HeapSort(p: PT; n: SizeUint; const cmp: IComparer<T>);
var
  temp: T;
  i: SizeInt;
begin
  for i := SizeUint(n - 2) div 2 downto 0 do
  begin
    temp := (p + i)^;
    HeapReplacePessimistic(p, n, i, temp, cmp);
  end;

  for i := n - 1 downto 1 do
  begin
    temp := (p + i)^;
    (p + i)^ := p^;
    HeapReplacePessimistic(p, i, 0, temp, cmp);
  end;
end;

{ HeapReplacePessimistic replaces q[id] with 'item' by doing something like

  startId := id;
  q[id] := item;
  id := HeapDownThoroughly(q, nq, id);
  id := HeapUpToId(q, nq, id, startId);

  Where 'HeapDownThoroughly' sinks the element all the way down, without stopping at the correct position, so it must float up afterwards.
  See Python's 'heapq' module for explanation why this is an improvement over simple HeapDown.
  TL;DR: HeapDownThoroughly uses 1 fewer comparison per level, and the item usually ends up close to the bottom, so these savings pay off.

  Moreover, heap invariant assumed for q[id .. nq - 1] rather than whole q[0 .. nq - 1] which matters when heapifying the array from the end. }

class procedure TArrayHelper<T>.HeapReplacePessimistic(q: PT; nq, id: SizeUint; const item: T; const cmp: IComparer<T>);
var
  iChild, iParent, start: SizeUint;
begin
  start := id;
  repeat
    iChild := 2 * id + 1; { childs of q[id] are q[2 * id + 1] ... q[2 * id + 2]. }
    if iChild >= nq then
      break;
    if (iChild + 1 < nq) and (cmp.Compare((q + iChild)^, (q + iChild + 1)^) < 0) then
      iChild := iChild + 1;
    (q + id)^ := (q + iChild)^;
    id := iChild;
  until false;

  while id > start do
  begin
    iParent := SizeUint(id - 1) div 2;
    if cmp.Compare((q + iParent)^, item) >= 0 then
      break;
    (q + id)^ := (q + iParent)^;
    id := iParent;
  end;
  (q + id)^ := item;
end;

class procedure TArrayHelper<T>.QuickSort(var AValues: array of T; ALeft, ARight: SizeInt;
  const AComparer: IComparer<T>);
var
  N: SizeInt;
begin
  N := ARight - ALeft + 1;

  { 32- and 64-bit integers in their own order: without a comparer call per comparison (SortOrdinals). GetTypeKind
    is known while compiling: other types keep only the line below. }
  if (GetTypeKind(T) in [tkInteger, tkInt64, tkQWord]) and ((SizeOf(T) = 4) or (SizeOf(T) = 8)) and
     (Pointer(AComparer) = Pointer(TComparer<T>.Default)) then
  begin
    if N > 1 then
      SortOrdinals(@AValues[ALeft], N, SizeOf(T),
        (GetTypeKind(T) = tkInt64) or ((GetTypeKind(T) = tkInteger) and (GetTypeData(TypeInfo(T))^.OrdType = otSLong)));
    Exit;
  end;

  if N > 1 then
    { Use BSR as a base-2 logarithm }
    QSort(
      PT(AValues) + ALeft,
      N,
      2 * BsrQWord(QWord(N)),
      AComparer
    );
end;

class function TArrayHelper<T>.BinarySearch(const AValues: array of T; const AItem: T;
  out ASearchResult: TBinarySearchResult; const AComparer: IComparer<T>;
  AIndex, ACount: SizeInt): Boolean;
var
  imin, imax, imid: SizeInt;
begin
  CheckArraySlice(AIndex,ACount,Length(AValues));
  { a zero count (including an empty array) searches nothing: no comparer
    call, no pointer formation; the candidate is the insertion point,
    aligned with the Delphi-compatible AFoundIndex overload }
  if ACount = 0 then
  begin
    ASearchResult.CompareResult := 0;
    ASearchResult.FoundIndex := -1;
    ASearchResult.CandidateIndex := AIndex;
    Exit(False);
  end;
  // continually narrow search until just one element remains
  imin := AIndex;
  imax := Pred(AIndex + ACount);

  // http://en.wikipedia.org/wiki/Binary_search_algorithm
  while (imin < imax) do
  begin
        imid := imin + ((imax - imin) shr 1);

        // code must guarantee the interval is reduced at each iteration
        // assert(imid < imax);
        // note: 0 <= imin < imax implies imid will always be less than imax

        ASearchResult.CompareResult := AComparer.Compare(AValues[imid], AItem);
        // reduce the search
        if (ASearchResult.CompareResult < 0) then
          imin := imid + 1
        else
        begin
          imax := imid;
          { Equality is not an exit: Delphi's BinarySearch is a lower-bound
            search and returns the first item from a run of equals. }
        end;
  end;
    // At exit of while:
    //   if A[] is empty, then imax < imin
    //   otherwise imax == imin

    // deferred test for equality

  { ACount>0 guarantees imin<=imax on entry and the loop keeps the
    invariant, so imax=imin holds here by construction }
  ASearchResult.CompareResult := AComparer.Compare(AValues[imin], AItem);
  ASearchResult.CandidateIndex := imin;
  if (ASearchResult.CompareResult = 0) then
  begin
    ASearchResult.FoundIndex := imin;
    Exit(True);
  end else
  begin
    ASearchResult.FoundIndex := -1;
    Exit(False);
  end;
end;


class procedure TArrayHelper<T>.Copy(const aSource: array of T; var aDestination: array of T; aCount: NativeInt);
begin
  Copy(aSource,aDestination,0,0,aCount);
end;

class procedure TArrayHelper<T>.Copy(const aSource: array of T; var aDestination: array of T; aSourceIndex, aDestIndex, aCount: SizeInt);

var
  I : SizeInt;

begin
  { the old NativeUInt(Index)+NativeUInt(Count) form wrapped for a negative
    index with a small count and admitted an out-of-bounds copy }
  CheckArraySlice(aSourceIndex,aCount,Length(aSource));
  CheckArraySlice(aDestIndex,aCount,Length(aDestination));
  if (Length(aSource)>0) and (Length(aDestination)>0) and
     (@aSource[0]=@aDestination[0]) then
    raise EArgumentException.Create(SErrSameArrays);
  if aCount=0 then
    exit;

  if IsManagedType(T) then
    begin
      for I:=0 to aCount-1 do
        aDestination[aDestIndex+i]:=aSource[aSourceIndex+i];
    end
  else
    Move(Pointer(@aSource[aSourceIndex])^, Pointer(@aDestination[aDestIndex])^, SizeOf(T)*aCount);
end;

class procedure TArrayHelper<T>.Reverse(const aSource: Tarray<T>; var aTarget: TArray<T>);

var
  lTmp : Array of T; // in case aSource=aTarget
  i,j, lLen : SizeInt;
begin
  lLen:=Length(aSource);
  SetLength(lTmp,lLen);
  j:=lLen-1;
  For I:=0 to lLen-1 do
    begin
    lTmp[j]:=aSource[i];
    Dec(j);
    end;
  aTarget:=lTmp;
end;


class function TArrayHelper<T>.Contains(const Args: array of T; const aItem: T; const AComparer: IComparer<T>): Boolean;
begin
  Result:=IndexOf(Args,aItem,aComparer)<>-1;
end;

class function TArrayHelper<T>.Concat(const Args: array of TArray<T>): TArray<T>;

var
  TotalLen: SizeInt;
  CurLen,Dest,i: SizeInt;

begin
  Result:=Nil;
  TotalLen:=0;
  for i:=0 to Length(Args)-1 do
    Inc(TotalLen,Length(Args[i]));
  SetLength(Result,TotalLen);
  Dest:=0;
  for i:=0 to Length(Args)-1 do
    begin
    CurLen:=Length(Args[i]);
    if CurLen>0 then
      begin
      Copy(Args[i],Result,0,Dest,CurLen);
      Inc(Dest,CurLen);
      end;
    end;
end;

class function TArrayHelper<T>.IndexOf(const Args: array of T; const aItem: T; const AComparer: IComparer<T>): SizeInt;
begin
  Result:=FirstIndexOf(Args,aItem,aComparer);
end;

class function TArrayHelper<T>.IndexOf(const Args: array of T; const aItem: T): SizeInt;
begin
  Result:=FirstIndexOf(Args,aItem,TComparer<T>.Default);
end;

class function TArrayHelper<T>.FirstIndexOf(const Args: array of T; const aItem: T; const AComparer: IComparer<T>): SizeInt;
var
  Len : SizeInt;
begin
  Result:=0;
  Len:=Length(Args);
  While (Result<Len) and (aComparer.Compare(Args[Result],aItem)<>0) do
    Inc(Result);
  if Result>=Len then
    Result:=-1;
end;

class function TArrayHelper<T>.FirstIndexOf(const Args: array of T; const aItem: T): SizeInt;
begin
  Result:=FirstIndexOf(Args,aItem,TComparer<T>.Default);
end;

class function TArrayHelper<T>.LastIndexOf(const Args: array of T; const aItem: T; const AComparer: IComparer<T>): SizeInt;

begin
  Result:=Length(Args)-1;
  While (Result>=0) and (aComparer.Compare(Args[Result],aItem)<>0) do
    Dec(Result);
end;

class function TArrayHelper<T>.LastIndexOf(const Args: array of T; const aItem: T): SizeInt;
begin
  Result:=LastIndexOf(Args,aItem,TComparer<T>.Default);
end;

class function TArrayHelper<T>.Min(const Args: array of T; const AComparer: IComparer<T>; const aDefault: T): T;
var
  Len : SizeInt;
begin
  Len:=Length(Args)-1;
  if Len>=0 then
    Result:=Args[Len]
  else
    Result:=aDefault;
  Dec(Len);
  While Len>=0 do
    begin
    if aComparer.Compare(Result,Args[Len])>0 then
      Result:=Args[Len];
    Dec(Len);
    end;
end;

class function TArrayHelper<T>.Min(const Args: array of T; const aDefault: T): T;
begin
  Result:=Min(Args,TComparer<T>.default,aDefault);
end;

class function TArrayHelper<T>.Max(const Args: array of T; const AComparer: IComparer<T>; const aDefault: T): T;
var
  Len : SizeInt;
begin
  Len:=Length(Args)-1;
  if Len>=0 then
    Result:=Args[Len]
  else
    Result:=aDefault;
  Dec(Len);
  While Len>=0 do
    begin
    if aComparer.Compare(Result,Args[Len])<0 then
      Result:=Args[Len];
    Dec(Len);
    end;
end;

class function TArrayHelper<T>.Max(const Args: array of T; const aDefault: T): T;
begin
  Result:=Max(Args,TComparer<T>.Default,aDefault);
end;

class function TArrayHelper<T>.BinarySearch(const AValues: array of T; const AItem: T;
  out AFoundIndex: SizeInt; const AComparer: IComparer<T>;
  AIndex, ACount: SizeInt): Boolean;
var
  imin, imax, imid: SizeInt;
  LCompare: SizeInt;
begin
  CheckArraySlice(AIndex,ACount,Length(AValues));
  { a zero count (including an empty array) searches nothing: no comparer
    call, no pointer formation; AFoundIndex is the insertion point - the
    measured DCC64 result (the old early exit returned -1 for an empty
    array and ran the comparer on AValues[AIndex] for a zero count, out
    of bounds when AIndex=Length) }
  if ACount = 0 then
  begin
    AFoundIndex := AIndex;
    Exit(False);
  end;

  // continually narrow search until just one element remains
  imin := AIndex;
  imax := Pred(AIndex + ACount);

  // http://en.wikipedia.org/wiki/Binary_search_algorithm
  while (imin < imax) do
  begin
        imid := imin + ((imax - imin) shr 1);

        // code must guarantee the interval is reduced at each iteration
        // assert(imid < imax);
        // note: 0 <= imin < imax implies imid will always be less than imax

        LCompare := AComparer.Compare(AValues[imid], AItem);
        // reduce the search
        if (LCompare < 0) then
          imin := imid + 1
        else
        begin
          imax := imid;
          { Keep narrowing left after equality, matching Delphi's
            first-equal result rather than returning an arbitrary match. }
        end;
  end;
    // At exit of while:
    //   if A[] is empty, then imax < imin
    //   otherwise imax == imin

    // deferred test for equality

  AFoundIndex := imin;
  LCompare := AComparer.Compare(AValues[imin], AItem);
  Result := (imax = imin) and (LCompare = 0);
  if not Result and (LCompare < 0) then
    Inc(AFoundIndex);
end;

{ TEnumerator<T> }

function TEnumerator<T>.DoMoveNext: boolean;
begin
  Result:=False;
end;

function TEnumerator<T>.MoveNext: boolean;
begin
  Exit(DoMoveNext);
end;

{ TEnumerable<T> }

function TEnumerable<T>.ToArrayImpl(ACount: SizeInt): TArray<T>;
var
  i: SizeInt;
  LEnumerator: TEnumerator<T>;
begin
  Result := nil;
  SetLength(Result, ACount);

  try
    LEnumerator := GetEnumerator;

    i := 0;
    while LEnumerator.MoveNext do
    begin
      Result[i] := LEnumerator.Current;
      Inc(i);
    end;
  finally
    LEnumerator.Free;
  end;
end;

function TEnumerable<T>.GetEnumerator: TEnumerator<T>;
begin
  Exit(DoGetEnumerator);
end;

{ a growing array, not a TList<T> buffer: with one, every TEnumerable<X> (a dictionary has three) specialized TList<X>
  with its sort helpers and comparers too - 170 KB of each user's ppu, read by every unit that uses it }
function TEnumerable<T>.ToArray: TArray<T>;
var
  LEnumerator: TEnumerator<T>;
  LCount: SizeInt;
begin
  Result := nil;
  LCount := 0;
  LEnumerator := GetEnumerator;
  try
    while LEnumerator.MoveNext do
    begin
      if LCount = Length(Result) then
        SetLength(Result, 4 + LCount * 2);
      Result[LCount] := LEnumerator.Current;
      Inc(LCount);
    end;
  finally
    LEnumerator.Free;
  end;
  SetLength(Result, LCount);
end;

{ TCustomList<T> }

class function TCustomList<T>.GrowCapacity(ACapacity: SizeInt): SizeInt;
begin
  if ACapacity=High(SizeInt) then
    OutOfMemoryError;
  if Assigned(GrowCollectionFunc) then
    Exit(GrowCollection(ACapacity,ACapacity+1));
  if ACapacity > 64 then
    Result := ACapacity + ACapacity div 2
  else if ACapacity > 8 then
    Result := ACapacity + 16
  else
    Result := ACapacity + 4;
  if Result < ACapacity then
    OutOfMemoryError;
end;

function TCustomList<T>.PrepareAddingItem: SizeInt;
begin
  Result := FLength;
  if Result > High(FItems) then
  begin
    if Result = High(Result) then
      OutOfMemoryError;
    SetLength(FItems, GrowCapacity(Result));
  end;
  Inc(FLength);
end;

function TCustomList<T>.PrepareAddingRange(ACount: SizeInt): SizeInt;
var
  LRequired: SizeInt;
begin
  if ACount < 0 then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);
  if ACount = 0 then
    Exit(FLength - 1);

  if ACount > High(FLength) - FLength then
    OutOfMemoryError;
  LRequired := FLength + ACount;

  Result := Length(FItems);
  if (Result<LRequired) and Assigned(GrowCollectionFunc) then
    Result:=GrowCollection(Result,LRequired)
  else
    while Result < LRequired do
      Result := GrowCapacity(Result);
  if Result <> Length(FItems) then
    SetLength(FItems, Result);

  Result := FLength;
  FLength := LRequired;
end;

function TCustomList<T>.ToArray: TArray<T>;
begin
  Result := Copy(FItems, 0, FLength);
end;

function TCustomList<T>.GetCount: SizeInt;
begin
  Result := FLength;
end;

procedure TCustomList<T>.Notify(const AValue: T; ACollectionNotification: TCollectionNotification);
begin
  if Assigned(FOnNotify) then
    FOnNotify(Self, AValue, ACollectionNotification);
end;

function TCustomList<T>.DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): T;
begin
  if (AIndex < 0) or (AIndex >= FLength) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  Result := FItems[AIndex];
  Dec(FLength);

  { every capacity slot of the backing array stays ALIVE (the dynamic
    array init/finalizes its full capacity): the removed value dies here
    through the user's Finalize (Result took its own copy above), the
    shift MOVES ownership byte-wise, and the vacated tail slot is born
    again - the Delphi hook order (finalize removed, initialize vacated).
    For plain types all of this compiles to the bare Move (dvl-0059) }
  System.Finalize(FItems[AIndex]);
  if AIndex <> FLength then
    RelocateOwned(FItems[AIndex + 1], FItems[AIndex], (FLength - AIndex) * SizeOf(T));
  System.Initialize(FItems[FLength]);

  Notify(Result, ACollectionNotification);
end;

function TCustomList<T>.GetCapacity: SizeInt;
begin
  Result := Length(FItems);
end;

{ TCustomListEnumerator<T> }

function TCustomListEnumerator<T>.DoMoveNext: boolean;
begin
  if FList.FLength <> FStartLength then
    RaiseCollectionChanged;
  Inc(FIndex);
  Result := FIndex < FStartLength;
end;

function TCustomListEnumerator<T>.DoGetCurrent: T;
begin
  Result := GetCurrent;
end;

function TCustomListEnumerator<T>.GetCurrent: T;
begin
  Result := FList.FItems[FIndex];
end;

function TCustomListEnumerator<T>.DirectCurrent: T;
begin
  Result := FList.FItems[FIndex];
end;

constructor TCustomListEnumerator<T>.Create(AList: TCustomList<T>);
begin
  inherited Create;
  FIndex := -1;
  FList := AList;
  FStartLength := AList.FLength;
end;

{ TList<T> }

function TList<T>.TEnumerator.MoveNext: boolean;
begin
  if FList.FLength <> FStartLength then
    RaiseCollectionChanged;
  Inc(FIndex);
  Result := FIndex < FStartLength;
end;

procedure TList<T>.InitializeList;
begin
end;

constructor TList<T>.Create;
begin
  InitializeList;
  FComparer := DefaultComparer;
  FUseDefaultComparer := True;
end;

constructor TList<T>.Create(const AComparer: IComparer<T>);
begin
  InitializeList;
  FComparer := AComparer;
  FUseDefaultComparer := False;
end;

constructor TList<T>.Create(ACollection: TList<T>);
begin
  Create;
  FItems := Copy(ACollection.FItems, 0, ACollection.FLength);
  FLength := Length(FItems);
end;

constructor TList<T>.Create(ACollection: TEnumerable<T>);
begin
  Create;
  InsertRange(0, ACollection);
end;

constructor TList<T>.Create(aValues : Array of T);
begin
  Create;
  AddRange(aValues);
end;

destructor TList<T>.Destroy;
begin
  SetCapacity(0);
  inherited;
end;

procedure TList<T>.SetCapacity(AValue: SizeInt);
begin
  if AValue < Count then
    Count := AValue;

  SetLength(FItems, AValue);
end;

procedure TList<T>.SetCount(AValue: SizeInt);
begin
  if AValue < 0 then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  if AValue > Capacity then
    Capacity := AValue;
  if AValue < Count then
    DeleteRange(AValue, Count - AValue);

  FLength := AValue;
end;

function TList<T>.DirectStorage: Boolean;
begin
  Result := (ClassInfo = TypeInfo(TList<T>)) and not Assigned(FOnNotify);
end;

function TList<T>.GetItem(AIndex: SizeInt): T;
begin
  if SizeUInt(AIndex) >= SizeUInt(FLength) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  Result := PT(PByte(Pointer(FItems)) + SizeUInt(AIndex) * SizeOf(T))^;
end;

procedure TList<T>.SetItem(AIndex: SizeInt; const AValue: T);
var
  Item: PT;
begin
  if SizeUInt(AIndex) >= SizeUInt(FLength) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);
  Item := PT(PByte(Pointer(FItems)) + SizeUInt(AIndex) * SizeOf(T));
  Notify(Item^, cnRemoved);
  Item^ := AValue;
  Notify(AValue, cnAdded);
end;

function TList<T>.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(Self);
end;

function TList<T>.DoGetEnumerator: {System.Generics.Collections.}TEnumerator<T>;
begin
  Result := GetEnumerator;
end;

{ Aggregate const parameters can borrow a slot. Scalars passed by value keep
  their original code, including in callers which inline Add. }
{$define ListItemMayAlias := ((SizeOf(T) > SizeOf(Pointer)) or (GetTypeKind(T) in [tkArray,tkRecord,tkObject,tkSString,tkVariant,tkSet,tkFile]))}

procedure TList<T>.OpenGap(AIndex, OldCount, ACount: SizeInt; InitializeGap: Boolean);
var
  I: SizeInt;
begin
  if AIndex = OldCount then Exit;
  { The backing array owns its spare slots too. Release the newly occupied
    tail before shifting ownership; only element-wise assignment needs live
    initialized destinations in the gap. }
  if IsManagedType(T) then
    for I := OldCount to OldCount + ACount - 1 do System.Finalize(FItems[I]);
  RelocateOwned(FItems[AIndex], FItems[AIndex + ACount], (OldCount - AIndex) * SizeOf(T));
  if IsManagedType(T) and InitializeGap then
    for I := AIndex to AIndex + ACount - 1 do System.Initialize(FItems[I]);
end;

procedure TList<T>.InsertFromStorage(AIndex: SizeInt; Value: Pointer; ElementSize: SizeUInt; ACount: SizeInt; SingleItem: Boolean);
var
  Saved: TArrayOfT;
  Source, OldCount, FirstSpare, LastSpare, I: SizeInt;
  Item: PT;
begin
  { Save the index before growth can replace the buffer. This path is only
    entered for a byte inside the allocation, which excludes empty records. }
  Source := (PtrUInt(Value) - PtrUInt(Pointer(FItems))) div ElementSize;
  OldCount := FLength;
  if Source < OldCount then
  begin
    FirstSpare := OldCount;
    LastSpare := Source + ACount;
  end
  else
  begin
    FirstSpare := Source;
    LastSpare := OldCount + ACount;
  end;
  if FirstSpare < LastSpare then SetLength(Saved, LastSpare - FirstSpare);

  if SingleItem then PrepareAddingItem else PrepareAddingRange(ACount);
  { These are the only source slots which will be overwritten. Take ownership
    without invoking a user Assign on a temporary. }
  for I := FirstSpare to LastSpare - 1 do
    SwapOwned(Saved[I - FirstSpare], FItems[I]);
  OpenGap(AIndex, OldCount, ACount, True);
  for I := 0 to ACount - 1 do
  begin
    if (Source >= FirstSpare) and (Source < LastSpare) then Item := @Saved[Source - FirstSpare]
    else if (Source >= AIndex) and (Source < OldCount) then Item := @FItems[Source + ACount]
    else Item := @FItems[Source];
    FItems[AIndex + I] := Item^;
    Notify(Item^, cnAdded);
    Inc(Source);
  end;
end;

{ Keep address-taking outside Add and InternalInsert. Even a constant-false
  generic branch taking @AValue makes the compiler spill an integer argument. }
function TList<T>.TryInsertBorrowed(AIndex: SizeInt; const AValue: T): Boolean;
var
  Source: Pointer;
begin
  Source := @AValue;
  {$push}{$Q-}{$R-}
  Result := ListItemMayAlias and (PtrUInt(Source) - PtrUInt(Pointer(FItems)) < SizeUInt(Length(FItems)) * SizeOf(T));
  {$pop}
  if not Result and IsManagedType(T) and not ListItemMayAlias and (AIndex < FLength) and (FLength <= High(FItems)) then
  begin
    { A by-value interface or string can still borrow the last strong owner
      in a spare slot which the insertion is about to release. }
    Source := @FItems[FLength];
    Result := (PPointer(@AValue)^ <> nil) and (PPointer(@AValue)^ = PPointer(Source)^);
  end;
  if Result then InsertFromStorage(AIndex, Source, SizeOf(T), 1, True);
end;

function TList<T>.Add(const AValue: T): SizeInt;
begin
  Result := FLength;
  { the two virtual calls below (PrepareAddingItem, Notify) cost more than
    the whole append for simple elements; exact TList<T> without a
    subscriber and with spare capacity takes the direct path.  No Exit in
    either branch: an early exit inlined into a caller's exception region
    is compiled as a local unwind call, which would cost more than the
    virtual calls this path removes }
  if (Result <= High(FItems)) and DirectStorage then
  begin
    Inc(FLength);
    FItems[Result] := AValue;
  end
  else if not ListItemMayAlias or not TryInsertBorrowed(Result, AValue) then
  begin
    Result := PrepareAddingItem;
    FItems[Result] := AValue;
    Notify(AValue, cnAdded);
  end;
end;

procedure TList<T>.AddRange(const AValues: array of T);
begin
  InsertRange(Count, AValues);
end;

procedure TList<T>.AddRange(const AEnumerable: IEnumerable<T>);
var
  LValue: T;
begin
  for LValue in AEnumerable do
    Add(LValue);
end;

procedure TList<T>.AddRange(AEnumerable: TEnumerable<T>);
begin
  InsertRange(Count, AEnumerable);
end;

procedure TList<T>.InternalInsert(AIndex: SizeInt; const AValue: T);
begin
  if (ListItemMayAlias or IsManagedType(T)) and TryInsertBorrowed(AIndex, AValue) then Exit;
  if (FLength <= High(FItems)) and DirectStorage then
  begin
    Inc(FLength);
    OpenGap(AIndex, FLength - 1, 1, True);
    FItems[AIndex] := AValue;
    { An assignment or a management operator may install a callback. The
      receiver here is exactly TList<T>, so Notify has no other observer. }
    if IsManagedType(T) and Assigned(FOnNotify) then Notify(AValue, cnAdded);
    Exit;
  end;

  OpenGap(AIndex, PrepareAddingItem, 1, True);
  FItems[AIndex] := AValue;
  Notify(AValue, cnAdded);
end;

{$undef ListItemMayAlias}

procedure TList<T>.Insert(AIndex: SizeInt; const AValue: T);
begin
  if (AIndex < 0) or (AIndex > Count) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  InternalInsert(AIndex, AValue);
end;

procedure TList<T>.InsertRange(AIndex: SizeInt; const AValues: array of T);
var
  i: SizeInt;
  LLength, OldCount, Spare: SizeInt;
  LValue: ^T;
  LDirect: Boolean;
begin
  if (AIndex < 0) or (AIndex > Count) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  LLength := Length(AValues);
  if LLength = 0 then
    Exit;
  { Unsigned distance tests membership with one comparison. A lower address
    wraps beyond the allocation; the product fits because FItems exists. }
  {$push}{$Q-}{$R-}
  if PtrUInt(@AValues[0]) - PtrUInt(Pointer(FItems)) < SizeUInt(Length(FItems)) * SizeOf(T) then
  {$pop}
  begin
    InsertFromStorage(AIndex, @AValues[0], SizeOf(T), LLength, False);
    Exit;
  end;

  { a managed RECORD - or a static ARRAY reaching one - may carry
    Copy/Assign management operators, which the byte-wise arm
    (Move + addref) would bypass: the user Assign lives in RTTI as
    mop Copy, and addref only runs mop AddRef, so a live-resource
    copy without the operator is double ownership.  Strings,
    interfaces and dynarrays keep the direct arm: their copy IS the
    addref.  DCC64 itself runs the operators here for both kinds
    (its pointer-sized managed-array crash is its own TListHelper
    misclassification, not a canon we reproduce) (dvl-0059) }
  LDirect := DirectStorage and not (IsManagedType(T) and (GetTypeKind(T) in [tkRecord, tkArray]));

  Spare := Length(FItems) - FLength;
  if LDirect and (LLength <= Spare) then
  begin
    OldCount := FLength;
    Inc(FLength, LLength);
  end
  else
    OldCount := PrepareAddingRange(LLength);
  OpenGap(AIndex, OldCount, LLength, not LDirect);

  { exact TList<T> without a subscriber never needs the virtual Notify
    call, so the elements go in as one block copy; the sources stay alive
    in AValues, so managed references are bumped once for the whole run
    (strings take the flattened loop with a hoisted multithread gate) }
  if LDirect then
  begin
    { Freshly grown slots are already empty. An append can overwrite owners
      in previously reserved slots; bulk Finalize skips trailing nils. }
    if IsManagedType(T) and (AIndex = OldCount) and (Spare > 0) then
    begin
      if Spare > LLength then Spare := LLength;
      System.Finalize(FItems[AIndex], Spare);
    end;
    System.Move(AValues[0], FItems[AIndex], LLength * SizeOf(T));
    if IsManagedType(T) then
      fpc_addref_array(@FItems[AIndex], TypeInfo(T), LLength);
    Exit;
  end;

  LValue := @AValues[0];
  for i := AIndex to Pred(AIndex + LLength) do
  begin
    FItems[i] := LValue^;
    Notify(LValue^, cnAdded);
    Inc(LValue);
  end;
end;

procedure TList<T>.InsertRange(AIndex: SizeInt; const AEnumerable: IEnumerable<T>);
var
  LValue: T;
  i: SizeInt;
begin
  if (AIndex < 0) or (AIndex > Count) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  i := 0;
  for LValue in AEnumerable do
  begin
    InternalInsert(Aindex + i, LValue);
    Inc(i);
  end;
end;

procedure TList<T>.InsertRange(AIndex: SizeInt; const AEnumerable: TEnumerable<T>);
var
  LList: TList<T>;
  LValue: T;
  LValues: TArray<T>;
  i:  SizeInt;
begin
  if (AIndex < 0) or (AIndex > Count) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  if AEnumerable is TList<T> then
  begin
    LList := TList<T>(AEnumerable);
    if LList = Self then
    begin
      LValues := ToArray;
      InsertRange(AIndex, LValues);
    end
    else
      InsertRange(AIndex, Slice(LList.FItems, LList.FLength));
    Exit;
  end;

  i := 0;
  for LValue in AEnumerable do
  begin
    InternalInsert(Aindex + i, LValue);
    Inc(i);
  end;
end;

procedure TList<T>.Pack;
var
  I, LOldLength, LWriteIndex: SizeInt;
begin
  if not IsManagedType(T) and DirectStorage and FUseDefaultComparer then
  begin
    LOldLength := FLength;
    LWriteIndex := 0;
    for I := 0 to LOldLength - 1 do
      if FComparer.Compare(FItems[I], Default(T)) <> 0 then
      begin
        if LWriteIndex <> I then
          FItems[LWriteIndex] := FItems[I];
        Inc(LWriteIndex);
      end;
    if LWriteIndex = LOldLength then
      Exit;
    FillChar(FItems[LWriteIndex],
      (LOldLength - LWriteIndex) * SizeOf(T), 0);
    FLength := LWriteIndex;
    Exit;
  end;

  Pack(
    function(const L, R: T): Boolean
    begin
      Result := FComparer.Compare(L, R) = 0;
    end);
end;

procedure TList<T>.Pack(const IsEmpty: TEmptyFunc);
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if IsEmpty(List[I], Default(T)) then
      DoRemove(I, cnRemoved);
end;

function TList<T>.Remove(const AValue: T): SizeInt;
begin
  Result := IndexOf(AValue);
  if Result >= 0 then
    DoRemove(Result, cnRemoved);
end;

function TList<T>.RemoveItem(const Value: T; Direction: TDirection): SizeInt;

begin
  if Direction=TDirection.FromBeginning then
    Result:=Remove(Value)
  else
    begin
    Result:=LastIndexOf(Value);
    if Result>=0 then
      DoRemove(Result, cnRemoved);
    end;
end;

{ the slow arm lives outside the inlined Delete on purpose: DoRemove is a
  FUNCTION returning the removed element, and a discarded record result
  needs a caller-frame managed temp - born in the prologue, buried in the
  unwind funclet - so keeping the call inside the inlined body charged
  every caller frame one user Initialize/Finalize pair even when this arm
  never ran (measured; meta-audit of dvl-0059).  Here the temp lives in
  this frame and is paid only when the arm actually runs }
procedure TList<T>.DeleteFallback(AIndex: SizeInt);
begin
  DoRemove(AIndex, cnRemoved);
end;

procedure TList<T>.Delete(AIndex: SizeInt);
begin
  { the virtual DoRemove materializes the removed element only to hand it
    to Notify; exact TList<T> without a subscriber skips that copy: the
    removed value dies through the user's Finalize, the shift moves
    ownership, the vacated tail slot is born again - the Delphi hook
    order, with no extra copy pair (dvl-0059).  Unmanaged elements past
    Count stay dead bytes (Delphi parity).  No Exit: this body is
    inlined, and an early exit inside a caller's exception region
    compiles into a local unwind call }
  if DirectStorage and (AIndex >= 0) and (AIndex < FLength) then
  begin
    System.Finalize(FItems[AIndex]);
    Dec(FLength);
    if AIndex <> FLength then
      RelocateOwned(FItems[AIndex + 1], FItems[AIndex],
        (FLength - AIndex) * SizeOf(T));
    System.Initialize(FItems[FLength]);
  end
  else
    DeleteFallback(AIndex);
end;

procedure TList<T>.DeleteRange(AIndex, ACount: SizeInt);
var
  LDeleted: array of T;
  i: SizeInt;
  LMoveDelta: SizeInt;
begin
  if (ACount < 0) or (AIndex < 0) or (AIndex > Count) or
      (ACount > Count - AIndex) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  if ACount = 0 then
    Exit;

  LMoveDelta := Count - (AIndex + ACount);
  if DirectStorage then
  begin
    { no subscriber - no snapshot needed.  The removed values die through
      the user's Finalize, the shift moves ownership, the vacated tail
      slots are born again; for plain types this is the bare Move
      (dvl-0059).  Unmanaged slots past Count stay dead bytes, as before }
    if IsManagedType(T) then
      for i := AIndex to Pred(AIndex + ACount) do
        System.Finalize(FItems[i]);
    if LMoveDelta <> 0 then
      RelocateOwned(FItems[AIndex + ACount], FItems[AIndex],
        LMoveDelta * SizeOf(T));
    if IsManagedType(T) then
      for i := Count - ACount to Pred(Count) do
        System.Initialize(FItems[i]);
    Dec(FLength, ACount);
    Exit;
  end;

  LDeleted := nil;
  SetLength(LDeleted, ACount);
  { our SetLength births every slot; the byte-wise Move below would bury
    those births alive - release them first, then the Move carries the
    ownership of the removed values into the snapshot (dvl-0059) }
  if IsManagedType(T) then
    for i := 0 to High(LDeleted) do
      System.Finalize(LDeleted[i]);
  RelocateOwned(FItems[AIndex], LDeleted[0], ACount * SizeOf(T));

  if LMoveDelta <> 0 then
    RelocateOwned(FItems[AIndex + ACount], FItems[AIndex], LMoveDelta * SizeOf(T));
  { the vacated tail slots are born again instead of zeroed; unmanaged
    slots past Count stay dead bytes }
  if IsManagedType(T) then
    for i := Count - ACount to Pred(Count) do
      System.Initialize(FItems[i]);

  Dec(FLength, ACount);

  for i := 0 to High(LDeleted) do
    Notify(LDeleted[i], cnRemoved);
end;

function TList<T>.ExtractIndex(const AIndex: SizeInt): T;
begin
  Result := DoRemove(AIndex, cnExtracted);
end;


function TList<T>.ExtractAt(const AIndex: SizeInt): T;
begin
  Result:=ExtractIndex(AIndex);
end;



function TList<T>.Extract(const AValue: T): T;
var
  LIndex: SizeInt;
begin
  LIndex := IndexOf(AValue);
  if LIndex < 0 then
    Exit(Default(T));

  Result := DoRemove(LIndex, cnExtracted);
end;

class procedure TList<T>.SwapUnmanaged(var Left, Right: T);
var
  Temp: T;
begin
  Temp := Left;
  Left := Right;
  Right := Temp;
end;

class procedure TList<T>.SwapManaged(var Left, Right: T);
var
  Temp: array[0..SizeOf(T)] of Byte;
begin
  { Move ownership without invoking Initialize, Finalize or a managed-record
    Assign operator.  The spare byte keeps zero-sized specializations legal;
    no move includes it. }
  RelocateOwned(Left, Temp, SizeOf(T));
  RelocateOwned(Right, Left, SizeOf(T));
  RelocateOwned(Temp, Right, SizeOf(T));
end;

class procedure TList<T>.SwapOwned(var Left, Right: T);
begin
  if IsManagedType(T) then
    SwapManaged(Left, Right)
  else
    SwapUnmanaged(Left, Right);
end;

procedure TList<T>.Exchange(AIndex1, AIndex2: SizeInt);
begin
  { DCC64 runs no checks here and corrupts the heap on an invalid index;
    that is a defect, not a contract - both indices are proven before the
    first FItems access (C-001/R-002) }
  if SizeUInt(AIndex1)>=SizeUInt(Count) then
    ErrorArgumentOutOfRange(AIndex1,Count-1,Self);
  if SizeUInt(AIndex2)>=SizeUInt(Count) then
    ErrorArgumentOutOfRange(AIndex2,Count-1,Self);
  SwapOwned(FItems[AIndex1], FItems[AIndex2]);
end;

procedure TList<T>.Move(AIndex, ANewIndex: SizeInt);
var
  { one extra byte keeps the declaration legal for SizeOf(T) = 0 (empty
    records back the set containers); the moves stay SizeOf(T) exact }
  LTemp: array[0..SizeOf(T)] of Byte;
begin
  { the equal-pair shortcut stays FIRST: DCC64 measures Move(i,i) with an
    invalid i as a no-op, not an error }
  if ANewIndex = AIndex then
    Exit;

  { source before destination - the DCC64 order, measured through the
    reported index of a both-invalid pair; the unchecked source used to
    read and shift through out-of-bounds memory }
  if SizeUInt(AIndex)>=SizeUInt(Count) then
    ErrorArgumentOutOfRange(AIndex,Count-1,Self);
  if SizeUInt(ANewIndex)>=SizeUInt(Count) then
    ErrorArgumentOutOfRange(ANewIndex,Count-1,Self);

  { a reorder is an ownership transfer, not a copy: DCC64 runs no user
    operator and no refcount traffic here - the value travels through a
    raw byte buffer, the shifted slots carry their values along, and
    every slot holds a live value throughout (dvl-0059 meta-audit; the
    old typed temp + Default reset + FillChar ran the operators over
    dead zeroes) }
  RelocateOwned(FItems[AIndex], LTemp, SizeOf(T));
  if AIndex < ANewIndex then
    RelocateOwned(FItems[Succ(AIndex)], FItems[AIndex], (ANewIndex - AIndex) * SizeOf(T))
  else
    RelocateOwned(FItems[ANewIndex], FItems[Succ(ANewIndex)], (AIndex - ANewIndex) * SizeOf(T));
  RelocateOwned(LTemp, FItems[ANewIndex], SizeOf(T));
end;

function TList<T>.First: T;
begin
  Result := Items[0];
end;

function TList<T>.Last: T;
begin
  Result := Items[Pred(Count)];
end;

procedure TList<T>.Clear;
begin
  if DirectStorage then
  begin
    FLength := 0;
    FItems := nil;
    Exit;
  end;

  SetCount(0);
  SetCapacity(0);
end;

procedure TList<T>.TrimExcess;
begin
  SetCapacity(Count);
end;

function TList<T>.Contains(const AValue: T): Boolean;
begin
  Result := IndexOf(AValue) >= 0;
end;

{ The kind of T is a constant of the specialization, the comparer flag is a field.
  The constant goes first: with short boolean evaluation a false constant on the
  left removes the whole arm from the specialization, while behind the field read
  it cannot (the read of Self.FUseDefaultComparer has to stay, and with it the
  arm, a test and a jump in every call of IndexOf for the other kinds). }
function TList<T>.IndexOf(const AValue: T): SizeInt;
var
  i: SizeInt;
  Items: Pointer;
  LCurrentUnicode: PUnicodeString;
  LUnicodeLength: SizeInt;
  LUnicodeValue: PUnicodeString;
begin
  if (GetTypeKind(T) = tkUString) and FUseDefaultComparer then
    begin
      if FLength=0 then
        Exit(-1);
      Items:=@FItems[0];
      LCurrentUnicode:=PUnicodeString(Items);
      LUnicodeValue:=PUnicodeString(@AValue);
      LUnicodeLength:=Length(LUnicodeValue^);
      for i:=0 to FLength-1 do
        if (Pointer(LCurrentUnicode[i])=Pointer(LUnicodeValue^)) or
           ((Length(LCurrentUnicode[i])=LUnicodeLength) and
            ((LUnicodeLength=0) or
             (System.CompareWord(LCurrentUnicode[i][1],LUnicodeValue^[1],
               LUnicodeLength)=0))) then
          Exit(i);
      Exit(-1);
    end;
  if (GetTypeKind(T) in [tkInteger,tkChar,tkEnumeration,tkSet,tkClass,
        tkWChar,tkBool,tkInt64,tkQWord,tkUChar,tkClassRef,tkPointer]) and
      (SizeOf(T) in [1,2,4,8]) and
      FUseDefaultComparer then
    begin
      if FLength=0 then
        Exit(-1);
      Items:=@FItems[0];
      case SizeOf(T) of
        1: Exit(System.IndexByte(Items^,FLength,PByte(@AValue)^));
        2: Exit(System.IndexWord(Items^,FLength,PWord(@AValue)^));
        4: Exit(System.IndexDWord(Items^,FLength,PCardinal(@AValue)^));
        8: Exit(System.IndexQWord(Items^,FLength,PQWord(@AValue)^));
      end;
      Exit(-1);
    end;
  for i := 0 to Count - 1 do
    if FComparer.Compare(AValue, FItems[i]) = 0 then
      Exit(i);
  Result := -1;
end;

function TList<T>.LastIndexOf(const AValue: T): SizeInt;
var
  i: SizeInt;
  Items: Pointer;
  LCurrentUnicode: PUnicodeString;
  LUnicodeLength: SizeInt;
  LUnicodeValue: PUnicodeString;
begin
  if (GetTypeKind(T) = tkUString) and FUseDefaultComparer then
    begin
      if FLength=0 then
        Exit(-1);
      Items:=@FItems[0];
      LCurrentUnicode:=PUnicodeString(Items);
      LUnicodeValue:=PUnicodeString(@AValue);
      LUnicodeLength:=Length(LUnicodeValue^);
      for i:=FLength-1 downto 0 do
        if (Pointer(LCurrentUnicode[i])=Pointer(LUnicodeValue^)) or
           ((Length(LCurrentUnicode[i])=LUnicodeLength) and
            ((LUnicodeLength=0) or
             (System.CompareWord(LCurrentUnicode[i][1],LUnicodeValue^[1],
               LUnicodeLength)=0))) then
          Exit(i);
      Exit(-1);
    end;
  if (GetTypeKind(T) in [tkInteger,tkChar,tkEnumeration,tkSet,tkClass,
        tkWChar,tkBool,tkInt64,tkQWord,tkUChar,tkClassRef,tkPointer]) and
      (SizeOf(T) in [1,2,4,8]) and
      FUseDefaultComparer then
    begin
      if FLength=0 then
        Exit(-1);
      Items:=@FItems[0];
      case SizeOf(T) of
        1:
          for i:=FLength-1 downto 0 do
            if PByte(Items)[i]=PByte(@AValue)^ then
              Exit(i);
        2:
          for i:=FLength-1 downto 0 do
            if PWord(Items)[i]=PWord(@AValue)^ then
              Exit(i);
        4:
          for i:=FLength-1 downto 0 do
            if PCardinal(Items)[i]=PCardinal(@AValue)^ then
              Exit(i);
        8:
          for i:=FLength-1 downto 0 do
            if PQWord(Items)[i]=PQWord(@AValue)^ then
              Exit(i);
      end;
      Exit(-1);
    end;
  for i := Count - 1 downto 0 do
    if FComparer.Compare(AValue, FItems[i]) = 0 then
      Exit(i);
  Result := -1;
end;

procedure TList<T>.Reverse;
var
  a, b: SizeInt;
begin
  a := 0;
  b := Count - 1;
  while a < b do
  begin
    SwapOwned(FItems[a], FItems[b]);
    Inc(a);
    Dec(b);
  end;
end;

class function TList<T>.CompareRaw(AContext, ALeft, ARight: Pointer): Integer;
type
  TComparerRef = IComparer<T>;
  PComparerRef = ^TComparerRef;
begin
  Result := PComparerRef(AContext)^.Compare(PT(ALeft)^, PT(ARight)^);
end;

class function TList<T>.DefaultComparer: IComparer<T>;
begin
  { the body of TComparer<T>.Default }
  if (GetTypeKind(T) in [tkUnknown, tkSet, tkFile, tkArray, tkRecord, tkObject]) or
     ((GetTypeKind(T) = tkEnumeration) and not Assigned(TypeInfo(T))) then
    Result := TBinaryComparer<T>.Create
  else
    Result := _LookupVtableInfo(giComparer, TypeInfo(T), SizeOf(T));
end;

procedure TList<T>.Sort;
begin
  Sort(FComparer);
end;

procedure TList<T>.Sort(const AComparer: IComparer<T>);
var
  LComparer: IComparer<T>;
begin
  if FLength <= 1 then
    Exit;
  LComparer := AComparer;
  if LComparer = nil then
    LComparer := DefaultComparer;
  { 32- and 64-bit integers in their own order: without a comparer call per comparison (SortOrdinals). GetTypeKind
    is known while compiling: other types keep only the SortRaw call. }
  if (GetTypeKind(T) in [tkInteger, tkInt64, tkQWord]) and ((SizeOf(T) = 4) or (SizeOf(T) = 8)) and
     (Pointer(LComparer) = Pointer(DefaultComparer)) then
    SortOrdinals(Pointer(FItems), FLength, SizeOf(T),
      (GetTypeKind(T) = tkInt64) or ((GetTypeKind(T) = tkInteger) and (GetTypeData(TypeInfo(T))^.OrdType = otSLong)))
  else
    SortRaw(Pointer(FItems), FLength, SizeOf(T), @CompareRaw, @LComparer);
end;

function TList<T>.BinarySearch(const AItem: T; out AIndex: SizeInt): Boolean;
begin
  Result := BinarySearch(AItem, AIndex, FComparer);
end;

function TList<T>.BinarySearch(const AItem: T; out AIndex: SizeInt; const AComparer: IComparer<T>): Boolean;
var
  LLow, LHigh, LMiddle: SizeInt;
begin
  { Delphi's lower bound: the first of a run of equals, or the insertion point }
  LLow := 0;
  LHigh := FLength - 1;
  while LLow <= LHigh do
  begin
    LMiddle := LLow + (LHigh - LLow) shr 1;
    if AComparer.Compare(FItems[LMiddle], AItem) < 0 then
      LLow := LMiddle + 1
    else
      LHigh := LMiddle - 1;
  end;
  AIndex := LLow;
  Result := (LLow < FLength) and (AComparer.Compare(FItems[LLow], AItem) = 0);
end;

function TList<T>.BinarySearch(const AItem: T; out AIndex: Integer): Boolean;
var
  NativeIndex: SizeInt;
begin
  Result := BinarySearch(AItem, NativeIndex, FComparer);
  AIndex := Integer(NativeIndex);
end;

function TList<T>.BinarySearch(const AItem: T; out AIndex: Integer;
  const AComparer: IComparer<T>): Boolean;
var
  NativeIndex: SizeInt;
begin
  Result := BinarySearch(AItem, NativeIndex, AComparer);
  AIndex := Integer(NativeIndex);
end;

{ TSortedList<T> }

procedure TSortedList<T>.InitializeList;
begin
  FSortStyle := cssAuto;
end;

function TSortedList<T>.Add(const AValue: T): SizeInt;
var
  LSearchResult: TBinarySearchResult;
begin
  if SortStyle <> cssAuto then
    Exit(inherited Add(AValue));
  if TArrayHelper<T>.BinarySearch(FItems, AValue, LSearchResult, FComparer, 0, Count) then
  case FDuplicates of
    dupAccept: Result := LSearchResult.FoundIndex;
    dupIgnore: Exit(LSearchResult.FoundIndex);
    dupError: raise EListError.Create(SCollectionDuplicate);
  end
  else
  begin
    { a smaller candidate (CompareResult<0) inserts after itself; otherwise
      insert at CandidateIndex - on a miss CompareResult=0 means a
      zero-count search, whose CandidateIndex is already the insertion
      point (the old -1 empty sentinel is gone) }
    if LSearchResult.CompareResult < 0 then
      Result := LSearchResult.CandidateIndex + 1
    else
      Result := LSearchResult.CandidateIndex;
  end;

  InternalInsert(Result, AValue);
end;

procedure TSortedList<T>.Insert(AIndex: SizeInt; const AValue: T);
begin
  if FSortStyle = cssAuto then
    raise EListError.Create(SSortedListError)
  else
    inherited;
end;

procedure TSortedList<T>.Exchange(AIndex1, AIndex2: SizeInt);
begin
  if FSortStyle = cssAuto then
    raise EListError.Create(SSortedListError)
  else
    inherited;
end;

procedure TSortedList<T>.Move(AIndex, ANewIndex: SizeInt);
begin
  if FSortStyle = cssAuto then
    raise EListError.Create(SSortedListError)
  else
    inherited;
end;

procedure TSortedList<T>.AddRange(const AValues: array of T);
var
  i: T;
begin
  for i in AValues do
    Add(i);
end;

procedure TSortedList<T>.InsertRange(AIndex: SizeInt; const AValues: array of T);
var
  LValue: T;
  i:  SizeInt;
begin
  if (AIndex < 0) or (AIndex > Count) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  i := 0;
  for LValue in AValues do
  begin
    InternalInsert(AIndex + i, LValue);
    Inc(i);
  end;
end;

function TSortedList<T>.GetSorted: boolean;
begin
  Result := FSortStyle in [cssAuto, cssUser];
end;

procedure TSortedList<T>.SetSorted(AValue: boolean);
begin
  if AValue then
    SortStyle := cssAuto
  else
    SortStyle := cssNone;
end;

procedure TSortedList<T>.SetSortStyle(AValue: TCollectionSortStyle);
begin
  if FSortStyle = AValue then
    Exit;
  if AValue = cssAuto then
    Sort;
  FSortStyle := AValue;
end;

function TSortedList<T>.ConsistencyCheck(ARaiseException: boolean = true): boolean;
var
  i: Integer;
  LCompare: SizeInt;
begin
  if Sorted then
  for i := 0 to Count-2 do
  begin
    LCompare := FComparer.Compare(FItems[i], FItems[i+1]);
    if LCompare = 0 then
    begin
      if Duplicates <> dupAccept then
        if ARaiseException then
          raise EListError.Create(SCollectionDuplicate)
        else
          Exit(False)
    end
    else
      if LCompare > 0 then
        if ARaiseException then
          raise EListError.Create(SCollectionInconsistency)
        else
          Exit(False)
  end;
  Result := True;
end;

{ TThreadList<T> }

constructor TThreadList<T>.Create;
begin
  inherited Create;
  FDuplicates:=dupIgnore;
{$ifdef FPC_HAS_FEATURE_THREADING}
  InitCriticalSection(FLock);
{$endif}
  FList := TList<T>.Create;
end;

destructor TThreadList<T>.Destroy;
begin
  LockList;
  try
    FList.Free;
    inherited Destroy;
  finally
    UnlockList;
{$ifdef FPC_HAS_FEATURE_THREADING}
    DoneCriticalSection(FLock);
{$endif}
  end;
end;

procedure TThreadList<T>.Add(const AValue: T);
begin
  LockList;
  try
    if (Duplicates = dupAccept) or (FList.IndexOf(AValue) = -1) then
      FList.Add(AValue)
    else if Duplicates = dupError then
      raise EArgumentException.CreateRes(@SDuplicatesNotAllowed);
  finally
    UnlockList;
  end;
end;

procedure TThreadList<T>.Remove(const AValue: T);
begin
  LockList;
  try
    FList.Remove(AValue);
  finally
    UnlockList;
  end;
end;

procedure TThreadList<T>.Clear;
begin
  LockList;
  try
    FList.Clear;
  finally
    UnlockList;
  end;
end;

function TThreadList<T>.LockList: TList<T>;
begin
  Result:=FList;
{$ifdef FPC_HAS_FEATURE_THREADING}
  System.EnterCriticalSection(FLock);
{$endif}
end;

procedure TThreadList<T>.UnlockList;
begin
{$ifdef FPC_HAS_FEATURE_THREADING}
  System.LeaveCriticalSection(FLock);
{$endif}
end;

{ TThreadedQueue<T> }

{ MoonCompiler bounded producer/consumer queue. No worker threads or polling. }

constructor TThreadedQueue<T>.Create(AQueueDepth: Integer; PushTimeout, PopTimeout: Cardinal);
begin
  inherited Create;
  InitCriticalSection(FGuard);
  If AQueueDepth < 0 then
    raise EArgumentOutOfRangeException.Create('Queue depth must not be negative');
  SetLength(FBuffer, AQueueDepth);
  FPushTimeout := PushTimeout;
  FPopTimeout := PopTimeout;
  FReadable := BasicEventCreate(nil, False, False, '');
  FWritable := BasicEventCreate(nil, False, False, '');
  If (FReadable = nil) or (FWritable = nil) then
    raise EInvalidOperation.Create('Cannot create queue events');
end;

destructor TThreadedQueue<T>.Destroy;
begin
  { Object lifetime belongs to the caller; no thread may still use this instance. }
  If FReadable <> nil then
    BasicEventDestroy(FReadable);
  If FWritable <> nil then
    BasicEventDestroy(FWritable);
  DoneCriticalSection(FGuard);
  inherited Destroy;
end;

function TThreadedQueue<T>.WaitReady(Event: PEventState; var Waiters: NativeInt; Timeout: Cardinal; Started: QWord): TWaitResult;
var
  Elapsed: QWord;
begin
  If Timeout <> High(Cardinal) then begin
    Elapsed := GetTickCount64 - Started;
    If Elapsed >= Timeout then
      Exit(wrTimeout);
    Dec(Timeout, Elapsed);
  end;
  { Called with FGuard held; registration and predicate changes share this lock. }
  Inc(Waiters);
  LeaveCriticalSection(FGuard);
  try
    Result := TWaitResult(BasicEventWaitFor(Timeout, Event));
  finally
    EnterCriticalSection(FGuard);
    Dec(Waiters);
  end;
end;

function TThreadedQueue<T>.PushItem(const AItem: T; out AQueueSize: NativeInt): TWaitResult;
var
  Started: QWord;
  Tail: NativeInt;
begin
  Started := GetTickCount64;
  EnterCriticalSection(FGuard);
  try
    repeat
      AQueueSize := FCount;
      If FClosed then
        Exit(wrSignaled); // Shutdown rejects new items.
      If FCount < Length(FBuffer) then begin
        Tail := FHead + FCount;
        If Tail >= Length(FBuffer) then
          Dec(Tail, Length(FBuffer));
        FBuffer[Tail] := AItem;
        Inc(FCount);
        Inc(FPushed);
        AQueueSize := FCount;
        If FReaders > 0 then
          BasicEventSetEvent(FReadable);
        Exit(wrSignaled);
      end;
      Result := WaitReady(FWritable, FWriters, FPushTimeout, Started);
    until Result <> wrSignaled;
  finally
    { Coalesced readiness also passes on when assignment or waiting fails. }
    If (FWriters > 0) and (FClosed or (FCount < Length(FBuffer))) then
      BasicEventSetEvent(FWritable);
    LeaveCriticalSection(FGuard);
  end;
end;

function TThreadedQueue<T>.PopItem(out AQueueSize: NativeInt; var AItem: T): TWaitResult;
var
  Started: QWord;
begin
  AItem := Default(T);
  Started := GetTickCount64;
  EnterCriticalSection(FGuard);
  try
    repeat
      AQueueSize := FCount;
      If FCount > 0 then begin
        AItem := FBuffer[FHead];
        FBuffer[FHead] := Default(T);
        Inc(FHead);
        If FHead = Length(FBuffer) then
          FHead := 0;
        Dec(FCount);
        Inc(FPopped);
        AQueueSize := FCount;
        If FWriters > 0 then
          BasicEventSetEvent(FWritable);
        Exit(wrSignaled);
      end;
      If FClosed then
        Exit(wrSignaled);
      Result := WaitReady(FReadable, FReaders, FPopTimeout, Started);
    until Result <> wrSignaled;
  finally
    { Do not strand another reader if assignment consumed the wakeup and raised. }
    If (FReaders > 0) and (FClosed or (FCount > 0)) then
      BasicEventSetEvent(FReadable);
    LeaveCriticalSection(FGuard);
  end;
end;

procedure TThreadedQueue<T>.Grow(ADelta: NativeInt);
var
  Expanded: array of T;
  I, Source: NativeInt;
begin
  If ADelta = 0 then
    Exit;
  EnterCriticalSection(FGuard);
  try
    If ((ADelta > 0) and (ADelta > High(NativeInt) - Length(FBuffer))) or
      (ADelta < FCount - Length(FBuffer)) then
      raise EArgumentOutOfRangeException.Create('Queue capacity overflow');
    SetLength(Expanded, Length(FBuffer) + ADelta);
    Source := FHead;
    for I := 0 to FCount - 1 do begin
      Expanded[I] := FBuffer[Source];
      Inc(Source);
      If Source = Length(FBuffer) then
        Source := 0;
    end;
    FBuffer := Expanded;
    FHead := 0;
    If (FWriters > 0) and (FClosed or (FCount < Length(FBuffer))) then
      BasicEventSetEvent(FWritable);
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

procedure TThreadedQueue<T>.DoShutDown;
begin
  EnterCriticalSection(FGuard);
  try
    FClosed := True;
    If FReaders > 0 then
      BasicEventSetEvent(FReadable);
    If FWriters > 0 then
      BasicEventSetEvent(FWritable);
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TThreadedQueue<T>.GetQueueSize: NativeInt;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FCount;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TThreadedQueue<T>.GetShutDown: Boolean;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FClosed;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TThreadedQueue<T>.GetTotalItemsPushed: UInt64;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FPushed;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TThreadedQueue<T>.GetTotalItemsPopped: UInt64;
begin
  EnterCriticalSection(FGuard);
  try
    Result := FPopped;
  finally
    LeaveCriticalSection(FGuard);
  end;
end;

function TThreadedQueue<T>.PushItem(const AItem: T): TWaitResult;
var
  Count: NativeInt;
begin
  Result := PushItem(AItem, Count);
end;

function TThreadedQueue<T>.PopItem(var AItem: T): TWaitResult;
var
  Count: NativeInt;
begin
  Result := PopItem(Count, AItem);
end;

function TThreadedQueue<T>.PopItem: T;
var
  Count: NativeInt;
begin
  Result := Default(T);
  PopItem(Count, Result);
end;

function TThreadedQueue<T>.PopItem(out AQueueSize: NativeInt): T;
begin
  Result := Default(T);
  PopItem(AQueueSize, Result);
end;

function TThreadedQueue<T>.PushItem(const AItem: T; out AQueueSize: Integer): TWaitResult;
var
  Count: NativeInt;
begin
  Result := PushItem(AItem, Count);
  AQueueSize := Count;
end;

function TThreadedQueue<T>.PopItem(out AQueueSize: Integer; var AItem: T): TWaitResult;
var
  Count: NativeInt;
begin
  Result := PopItem(Count, AItem);
  AQueueSize := Count;
end;

function TThreadedQueue<T>.PopItem(out AQueueSize: Integer): T;
begin
  Result := Default(T);
  PopItem(AQueueSize, Result);
end;

{ TQueue<T>.TEnumerator }

constructor TQueue<T>.TEnumerator.Create(AQueue: TQueue<T>);
begin
  inherited Create(AQueue);

  FIndex := Pred(AQueue.FLow);
  FStartLow := AQueue.FLow;
end;

function TQueue<T>.TEnumerator.MoveNext: boolean;
begin
  if (FList.FLength <> FStartLength) or (TQueue<T>(FList).FLow <> FStartLow) then
    RaiseCollectionChanged;
  Inc(FIndex);
  Result := FIndex < FStartLength;
end;

{ TQueue<T> }

function TQueue<T>.PrepareAddingItem: SizeInt;
begin
  repeat
    result := FLength;
    if result <= High(FItems) then
    begin
      FLength := result + 1;
      exit;
    end;

    if SizeUint(FLow) >= 4 + SizeUint(result) div 4 then
      // If the empty space at the beginning is comparable to queue size, convert
      //
      // .......QQQQQQQQQ
      //        ↑FLow    ↑FLength=length(FItems)
      //
      // to
      //
      // QQQQQQQQQ.......
      // ↑FLow=0
      //
      // and retry the shortcut above.
      MoveToFront
    else
      exit(inherited);
  until false;
end;

function TQueue<T>.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(Self);
end;

function TQueue<T>.DoGetEnumerator: {System.Generics.Collections.}TEnumerator<T>;
begin
  Result := GetEnumerator;
end;

function TQueue<T>.DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): T;
begin
  if Count = 0 then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  Result := FItems[AIndex];
  FItems[AIndex] := Default(T);
  Inc(FLow);
  if FLow = FLength then
  begin
    FLow := 0;
    FLength := 0;
  end;
  Notify(Result, ACollectionNotification);
end;

procedure TQueue<T>.MoveToFront;
var
  i: SizeInt;
begin
  if FLength > FLow then
  begin
    { Dequeued prefix slots are still alive (DoRemove assigns Default(T)).
      They are about to be overwritten by the active suffix, so bury those
      idle values first.  The overlapping remainder is an ownership move;
      the duplicated tail is re-born below. }
    if IsManagedType(T) and (FLow > 0) then
      for i := 0 to Pred(FLow) do
        System.Finalize(FItems[i]);
    RelocateOwned(FItems[FLow], FItems[0], (FLength - FLow) * SizeOf(T));
    { the shift moved the tail slots' ownership to the front; every
      capacity slot stays alive, so the vacated tail is born again
      instead of zeroed - zero slots would hand the user's Finalize
      dead zeroes when the array dies (dvl-0059 model, PENDING 10) }
    if IsManagedType(T) then
      for i := FLength - FLow to Pred(FLength) do
        System.Initialize(FItems[i]);
  end;

  FLength := FLength - FLow;
  FLow := 0;
end;

procedure TQueue<T>.SetCapacity(AValue: SizeInt);
begin
  if AValue < Count then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  if AValue = FLength then
    Exit;

  MoveToFront;
  SetLength(FItems, AValue);
end;

function TQueue<T>.GetCount: SizeInt;
begin
  Result := FLength - FLow;
end;

function TQueue<T>.ToArray: TArray<T>;
begin
  Result:=Copy(FItems,FLow,Count);
end;

constructor TQueue<T>.Create(ACollection: TEnumerable<T>);
var
  LItem: T;
begin
  for LItem in ACollection do
    Enqueue(LItem);
end;

destructor TQueue<T>.Destroy;
begin
  Clear;
  Inherited;
end;

procedure TQueue<T>.Enqueue(const AValue: T);
var
  LIndex: SizeInt;
begin
  LIndex := PrepareAddingItem;
  FItems[LIndex] := AValue;
  Notify(AValue, cnAdded);
end;

function TQueue<T>.Dequeue: T;
begin
  Result := DoRemove(FLow, cnRemoved);
end;

function TQueue<T>.Extract: T;
begin
  Result := DoRemove(FLow, cnExtracted);
end;

function TQueue<T>.Peek: T;
begin
  if (Count = 0) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  Result := FItems[FLow];
end;

procedure TQueue<T>.Clear;
begin
  while Count <> 0 do
    Dequeue;
  FLow := 0;
  FLength := 0;
end;

procedure TQueue<T>.TrimExcess;
begin
  SetCapacity(Count);
end;

{ TStack<T> }

function TStack<T>.TEnumerator.MoveNext: boolean;
begin
  if FList.FLength <> FStartLength then
    RaiseCollectionChanged;
  Inc(FIndex);
  Result := FIndex < FStartLength;
end;

function TStack<T>.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(Self);
end;

function TStack<T>.DoGetEnumerator: {System.Generics.Collections.}TEnumerator<T>;
begin
  Result := GetEnumerator;
end;

constructor TStack<T>.Create(ACollection: TEnumerable<T>);
var
  LItem: T;
begin
  for LItem in ACollection do
    Push(LItem);
end;

function TStack<T>.DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): T;
begin
  if (AIndex < 0) or (Count = 0) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  Result := FItems[AIndex];
  FItems[AIndex] := Default(T);
  Dec(FLength);
  Notify(Result, ACollectionNotification);
end;

destructor TStack<T>.Destroy;
begin
  Clear;
  Inherited;
end;

procedure TStack<T>.Clear;
begin
  while Count <> 0 do
    Pop;
end;

procedure TStack<T>.SetCapacity(AValue: SizeInt);
begin
  if AValue < Count then
    AValue := Count;

  SetLength(FItems, AValue);
end;

procedure TStack<T>.Push(const AValue: T);
var
  LIndex: SizeInt;
begin
  LIndex := PrepareAddingItem;
  FItems[LIndex] := AValue;
  Notify(AValue, cnAdded);
end;

function TStack<T>.Pop: T;
begin
  Result := DoRemove(FLength - 1, cnRemoved);
end;

function TStack<T>.Peek: T;
begin
  if (Count = 0) then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  Result := FItems[FLength - 1];
end;

function TStack<T>.Extract: T;
begin
  Result := DoRemove(FLength - 1, cnExtracted);
end;

procedure TStack<T>.TrimExcess;
begin
  SetCapacity(Count);
end;

{ TObjectList<T> }

procedure TObjectList<T>.Notify(const AValue: T; ACollectionNotification: TCollectionNotification);
begin
  inherited Notify(AValue, ACollectionNotification);

  if FObjectsOwner and (ACollectionNotification = cnRemoved) then
    TObject(AValue).Free;
end;

constructor TObjectList<T>.Create(AOwnsObjects: Boolean);
begin
  inherited Create;

  FObjectsOwner := AOwnsObjects;
end;

constructor TObjectList<T>.Create(const AComparer: IComparer<T>; AOwnsObjects: Boolean);
begin
  inherited Create(AComparer);

  FObjectsOwner := AOwnsObjects;
end;

constructor TObjectList<T>.Create(ACollection: TEnumerable<T>; AOwnsObjects: Boolean);
begin
  inherited Create(ACollection);

  FObjectsOwner := AOwnsObjects;
end;

{ TObjectQueue<T> }

procedure TObjectQueue<T>.Notify(const AValue: T; ACollectionNotification: TCollectionNotification);
begin
  inherited Notify(AValue, ACollectionNotification);
  if FObjectsOwner and (ACollectionNotification = cnRemoved) then
    TObject(AValue).Free;
end;

constructor TObjectQueue<T>.Create(AOwnsObjects: Boolean);
begin
  inherited Create;

  FObjectsOwner := AOwnsObjects;
end;

constructor TObjectQueue<T>.Create(ACollection: TEnumerable<T>; AOwnsObjects: Boolean);
begin
  inherited Create(ACollection);

  FObjectsOwner := AOwnsObjects;
end;

procedure TObjectQueue<T>.Dequeue;
begin
  inherited Dequeue;
end;

{ TObjectStack<T> }

procedure TObjectStack<T>.Notify(const AValue: T; ACollectionNotification: TCollectionNotification);
begin
  inherited Notify(AValue, ACollectionNotification);
  if FObjectsOwner and (ACollectionNotification = cnRemoved) then
    TObject(AValue).Free;
end;

constructor TObjectStack<T>.Create(AOwnsObjects: Boolean);
begin
  inherited Create;

  FObjectsOwner := AOwnsObjects;
end;

constructor TObjectStack<T>.Create(ACollection: TEnumerable<T>; AOwnsObjects: Boolean);
begin
  inherited Create(ACollection);

  FObjectsOwner := AOwnsObjects;
end;

function TObjectStack<T>.Pop: T;
begin
  Result := inherited Pop;
end;


{
    This file is part of the Free Pascal/NewPascal run time library.
    Copyright (c) 2014 by Maciej Izak (hnb)
    member of the NewPascal development team (http://newpascal.org)

    Copyright(c) 2004-2018 DaThoX

    It contains the generics collections library

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

    Acknowledgment

    Thanks to Sphere 10 Software (http://sphere10.com) for sponsoring
    many new types and major refactoring of entire library

    Thanks to mORMot (http://synopse.info) project for the best implementations
    of hashing functions like crc32c and xxHash32 :)

 **********************************************************************}

{ TPair<TKey,TValue> }

class function TPair<TKey, TValue>.Create(AKey: TKey;
  AValue: TValue): TPair<TKey, TValue>;
begin
  Result.Key := AKey;
  Result.Value := AValue;
end;

{ TFlatKey<TKey> }

class function TFlatKey<TKey>.IsFlatKind: Boolean;
begin
  { key kinds whose default comparer is plain equality of the value
    (strings: of the content), so FlatEquals can stand in for it.  An
    enumeration without RTTI (one with gaps, such as (a = 0, b = 2)) is
    left out: its default comparer is not a static instance but a new
    TBinaryEqualityComparer object on every Default call, so the address
    cached in FDefaultComparer would name a freed object, and a user
    comparer allocated later at that address would pass for the default
    and lose its Equals/GetHashCode to the flat path. }
  Result := (GetTypeKind(TKey) in Kinds) and
    not ((GetTypeKind(TKey) = tkEnumeration) and not Assigned(TypeInfo(TKey)));
end;

class function TFlatKey<TKey>.Hash(const AKey: TKey): UInt32;
var
  LWide: UInt64;
begin
  case GetTypeKind(TKey) of
    tkUString:
      Result := TDefaultHashFactory.GetHashCode(@PUnicodeString(@AKey)^[1],
        Length(PUnicodeString(@AKey)^) * SizeOf(UnicodeChar), 0);
    tkAString:
      Result := TDefaultHashFactory.GetHashCode(@PAnsiString(@AKey)^[1],
        Length(PAnsiString(@AKey)^) * SizeOf(AnsiChar), 0);
  else
    { ordinals and pointers: the MurmurHash3 finalizer (two multiplies,
      three shift-xors) of the value itself.  Every input bit reaches every
      index bit, so aligned pointers (objects come from the allocator at a
      32/64-byte stride), sequential ids and keys that differ only in their
      high half all spread like random keys.  The CRC of the raw bytes that
      the default comparer computes collapses on the pointer population
      (two live buckets out of four, ten probes per lookup at 512 keys);
      a single Fibonacci multiply collapses on keys that differ only in
      their high 32 bits.  A flat table therefore does not share the hash
      values of the default comparer - the enumeration order of a
      dictionary with such keys differs from the comparer path, which the
      unordered container does not promise anyway. }
    case SizeOf(TKey) of
      1, 2, 4:
        begin
          case SizeOf(TKey) of
            1: Result := PByte(@AKey)^;
            2: Result := PWord(@AKey)^;
          else
            Result := PCardinal(@AKey)^;
          end;
          Result := Result xor (Result shr 16);
          Result := Result * UInt32($85EBCA6B);
          Result := Result xor (Result shr 13);
          Result := Result * UInt32($C2B2AE35);
          Result := Result xor (Result shr 16);
        end;
    else
      LWide := PQWord(@AKey)^;
      { a class key whose class overrides GetHashCode is hashed by that
        (Delphi's contract for object keys: Equals/GetHashCode decide);
        a plain object is its address - one VMT slot compare per hash }
      if (GetTypeKind(TKey) = tkClass) and (LWide <> 0) and
          (PVmt(PPointer(LWide)^)^.vGetHashCode <> CodePointer(@TObject.GetHashCode)) then
        LWide := UInt64(TObject(Pointer(LWide)).GetHashCode);
      LWide := LWide xor (LWide shr 33);
      LWide := LWide * UInt64($FF51AFD7ED558CCD);
      LWide := LWide xor (LWide shr 33);
      LWide := LWide * UInt64($C4CEB9FE1A85EC53);
      LWide := LWide xor (LWide shr 33);
      Result := UInt32(LWide);
    end;
  end;
end;

class function TFlatKey<TKey>.Same(const ALeft, ARight: TKey): Boolean;
begin
  case GetTypeKind(TKey) of
    tkUString:
      Result := PUnicodeString(@ALeft)^ = PUnicodeString(@ARight)^;
    tkAString:
      Result := PAnsiString(@ALeft)^ = PAnsiString(@ARight)^;
  else
    case SizeOf(TKey) of
      1: Result := PByte(@ALeft)^ = PByte(@ARight)^;
      2: Result := PWord(@ALeft)^ = PWord(@ARight)^;
      4: Result := PCardinal(@ALeft)^ = PCardinal(@ARight)^;
      8:
        begin
          Result := PQWord(@ALeft)^ = PQWord(@ARight)^;
          { two distinct objects are equal when the left one's class says
            so (an overridden Equals); a plain object only equals itself }
          if (GetTypeKind(TKey) = tkClass) and not Result and
              (PQWord(@ALeft)^ <> 0) and (PQWord(@ARight)^ <> 0) and
              (PVmt(PPointer(PPointer(@ALeft)^)^)^.vEquals <> CodePointer(@TObject.Equals)) then
            Result := TObject(PPointer(@ALeft)^).Equals(TObject(PPointer(@ARight)^));
        end;
    else
      Result := CompareByte(ALeft, ARight, SizeOf(TKey)) = 0;
    end;
  end;
end;

{ TDictionary<TKey, TValue>.TPairEnumerator }

constructor TDictionary<TKey, TValue>.TPairEnumerator.Create(ADictionary: TDictionary<TKey, TValue>);
begin
  inherited Create;
  FDictionary := ADictionary;
  FIndex := -1;
  FVersion := ADictionary.FVersion;
end;

function TDictionary<TKey, TValue>.TPairEnumerator.GetCurrent: TPair<TKey, TValue>;
begin
  Result := FDictionary.FItems[FIndex].Pair;
end;

function TDictionary<TKey, TValue>.TPairEnumerator.DoGetCurrent: TPair<TKey, TValue>;
begin
  Result := GetCurrent;
end;

function TDictionary<TKey, TValue>.TPairEnumerator.MoveNext: Boolean;
var
  LLength: SizeInt;
begin
  if FVersion <> FDictionary.FVersion then
    RaiseCollectionChanged;
  LLength := Length(FDictionary.FItems);
  repeat
    Inc(FIndex);
    if FIndex >= LLength then
      Exit(False);
  until (FDictionary.FItems[FIndex].Hash and UInt32.GetSignMask) <> 0;
  Result := True;
end;

function TDictionary<TKey, TValue>.TPairEnumerator.DoMoveNext: Boolean;
begin
  Result := MoveNext;
end;

{ TDictionary<TKey, TValue>.TKeyEnumerator }

constructor TDictionary<TKey, TValue>.TKeyEnumerator.Create(ADictionary: TDictionary<TKey, TValue>);
begin
  inherited Create;
  FDictionary := ADictionary;
  FIndex := -1;
  FVersion := ADictionary.FVersion;
end;

function TDictionary<TKey, TValue>.TKeyEnumerator.GetCurrent: TKey;
begin
  Result := FDictionary.FItems[FIndex].Pair.Key;
end;

function TDictionary<TKey, TValue>.TKeyEnumerator.DoGetCurrent: TKey;
begin
  Result := GetCurrent;
end;

function TDictionary<TKey, TValue>.TKeyEnumerator.MoveNext: Boolean;
var
  LLength: SizeInt;
begin
  if FVersion <> FDictionary.FVersion then
    RaiseCollectionChanged;
  LLength := Length(FDictionary.FItems);
  repeat
    Inc(FIndex);
    if FIndex >= LLength then
      Exit(False);
  until (FDictionary.FItems[FIndex].Hash and UInt32.GetSignMask) <> 0;
  Result := True;
end;

function TDictionary<TKey, TValue>.TKeyEnumerator.DoMoveNext: Boolean;
begin
  Result := MoveNext;
end;

{ TDictionary<TKey, TValue>.TValueEnumerator }

constructor TDictionary<TKey, TValue>.TValueEnumerator.Create(ADictionary: TDictionary<TKey, TValue>);
begin
  inherited Create;
  FDictionary := ADictionary;
  FIndex := -1;
  FVersion := ADictionary.FVersion;
end;

function TDictionary<TKey, TValue>.TValueEnumerator.GetCurrent: TValue;
begin
  Result := FDictionary.FItems[FIndex].Pair.Value;
end;

function TDictionary<TKey, TValue>.TValueEnumerator.DoGetCurrent: TValue;
begin
  Result := GetCurrent;
end;

function TDictionary<TKey, TValue>.TValueEnumerator.MoveNext: Boolean;
var
  LLength: SizeInt;
begin
  if FVersion <> FDictionary.FVersion then
    RaiseCollectionChanged;
  LLength := Length(FDictionary.FItems);
  repeat
    Inc(FIndex);
    if FIndex >= LLength then
      Exit(False);
  until (FDictionary.FItems[FIndex].Hash and UInt32.GetSignMask) <> 0;
  Result := True;
end;

function TDictionary<TKey, TValue>.TValueEnumerator.DoMoveNext: Boolean;
begin
  Result := MoveNext;
end;

{ TDictionary<TKey, TValue>.TKeyCollection }

constructor TDictionary<TKey, TValue>.TKeyCollection.Create(ADictionary: TDictionary<TKey, TValue>);
begin
  inherited Create;
  FDictionary := ADictionary;
end;

function TDictionary<TKey, TValue>.TKeyCollection.GetCount: SizeInt;
begin
  Result := FDictionary.FItemsLength;
end;

function TDictionary<TKey, TValue>.TKeyCollection.DoGetEnumerator: TEnumerator<TKey>;
begin
  Result := TKeyEnumerator.Create(FDictionary);
end;

function TDictionary<TKey, TValue>.TKeyCollection.GetEnumerator: TKeyEnumerator;
begin
  Result := TKeyEnumerator.Create(FDictionary);
end;

function TDictionary<TKey, TValue>.TKeyCollection.ToArray: TArray<TKey>;
var
  LIndex, LCount: SizeInt;
  LItem: PItem;
begin
  Result := nil;
  SetLength(Result, FDictionary.FItemsLength);
  LCount := 0;
  for LIndex := 0 to High(FDictionary.FItems) do
  begin
    LItem := @FDictionary.FItems[LIndex];
    if (LItem.Hash and UInt32.GetSignMask) <> 0 then
    begin
      Result[LCount] := LItem.Pair.Key;
      Inc(LCount);
    end;
  end;
end;

{ TDictionary<TKey, TValue>.TValueCollection }

constructor TDictionary<TKey, TValue>.TValueCollection.Create(ADictionary: TDictionary<TKey, TValue>);
begin
  inherited Create;
  FDictionary := ADictionary;
end;

function TDictionary<TKey, TValue>.TValueCollection.GetCount: SizeInt;
begin
  Result := FDictionary.FItemsLength;
end;

function TDictionary<TKey, TValue>.TValueCollection.DoGetEnumerator: TEnumerator<TValue>;
begin
  Result := TValueEnumerator.Create(FDictionary);
end;

function TDictionary<TKey, TValue>.TValueCollection.GetEnumerator: TValueEnumerator;
begin
  Result := TValueEnumerator.Create(FDictionary);
end;

function TDictionary<TKey, TValue>.TValueCollection.ToArray: TArray<TValue>;
var
  LIndex, LCount: SizeInt;
  LItem: PItem;
begin
  Result := nil;
  SetLength(Result, FDictionary.FItemsLength);
  LCount := 0;
  for LIndex := 0 to High(FDictionary.FItems) do
  begin
    LItem := @FDictionary.FItems[LIndex];
    if (LItem.Hash and UInt32.GetSignMask) <> 0 then
    begin
      Result[LCount] := LItem.Pair.Value;
      Inc(LCount);
    end;
  end;
end;

{ TDictionary<TKey, TValue> }

constructor TDictionary<TKey, TValue>.Create;
begin
  Create(0, nil);
end;

constructor TDictionary<TKey, TValue>.Create(ACapacity: SizeInt);
begin
  Create(ACapacity, nil);
end;

constructor TDictionary<TKey, TValue>.Create(const AComparer: IEqualityComparer<TKey>);
begin
  Create(0, AComparer);
end;

constructor TDictionary<TKey, TValue>.Create(ACapacity: SizeInt; const AComparer: IEqualityComparer<TKey>);
var
  LKeyProc: TKeyNotifyProc;
  LValueProc: TValueNotifyProc;
  LBase: TMethod;
  LDefault: Pointer;
begin
  inherited Create;
  if ACapacity < 0 then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  { a nil comparer means the default one, as in Delphi }
  if AComparer = nil then
    FEqualityComparer := TEqualityComparer<TKey>.Default(TDefaultHashFactory)
  else
    FEqualityComparer := AComparer;

  { a descendant that overrides KeyNotify or ValueNotify (TObjectDictionary,
    user classes) must keep receiving them whether a handler is assigned or
    not: compare the instance's virtual slots with this class's methods }
  LKeyProc := KeyNotify;
  LBase.Code := @TNotifyBase.KeyNotify;
  FNotifyOverride := TMethod(LKeyProc).Code <> LBase.Code;
  LValueProc := ValueNotify;
  LBase.Code := @TNotifyBase.ValueNotify;
  FNotifyOverride := FNotifyOverride or (TMethod(LValueProc).Code <> LBase.Code);
  UpdateNotify;

  if TFlatKey<TKey>.IsFlatKind then
  begin
    LDefault := FDefaultComparer;
    if LDefault = nil then
    begin
      LDefault := Pointer(TEqualityComparer<TKey>.Default(TDefaultHashFactory));
      FDefaultComparer := LDefault;
    end;
    FFlat := Pointer(FEqualityComparer) = LDefault;
  end;

  if ACapacity > 0 then
    SetCapacity(ACapacity);
end;

constructor TDictionary<TKey, TValue>.Create(const ACollection: TEnumerable<TPair<TKey, TValue>>);
begin
  Create(ACollection, nil);
end;

constructor TDictionary<TKey, TValue>.Create(const ACollection: TEnumerable<TPair<TKey, TValue>>;
  const AComparer: IEqualityComparer<TKey>);
var
  LItem: TPair<TKey, TValue>;
begin
  Create(0, AComparer);
  if ACollection <> nil then
    for LItem in ACollection do
      AddOrSetValue(LItem.Key, LItem.Value);
end;

constructor TDictionary<TKey, TValue>.Create(const AItems: array of TPair<TKey, TValue>);
begin
  Create(AItems, nil);
end;

constructor TDictionary<TKey, TValue>.Create(const AItems: array of TPair<TKey, TValue>;
  const AComparer: IEqualityComparer<TKey>);
var
  LItem: TPair<TKey, TValue>;
begin
  Create(Length(AItems), AComparer);
  for LItem in AItems do
    AddOrSetValue(LItem.Key, LItem.Value);
end;

destructor TDictionary<TKey, TValue>.Destroy;
begin
  Clear;
  FKeys.Free;
  FValues.Free;
  inherited;
end;

function TDictionary<TKey, TValue>.FlatFindForHash(const AItems: TItemsArray; const AKey: TKey;
  AHash: UInt32): SizeInt;
var
  LItem: PItem;
  m: SizeInt;
begin
  m := Length(AItems);
  { the probe is the body of the test and the empty table's -1 comes after
    it: the lookup falls through one conditional jump into the probe.  With
    Exit(-1) up front the store and a jump sat between the test and the
    probe, and every lookup took a branch over them unless the optimizer
    could move the store above the test - a matter of the caller's
    registers (Zen 5 mispredicts its probes after such a branch, u64-string
    misses); a store above a plain Exit costs two instructions per lookup }
  if m <> 0 then
  begin
    Result := AHash and (m - 1);
    LItem := @AItems[Result];
    repeat
      if (LItem.Hash and UInt32.GetSignMask) = 0 then
        Exit(not Result);
      if (LItem.Hash = AHash) and TFlatKey<TKey>.Same(AKey, LItem.Pair.Key) then
        Exit;
      Inc(Result);
      Inc(LItem);
      if Result = m then
      begin
        Result := 0;
        LItem := @AItems[0];
      end;
    until False;
  end;
  Result := -1;
end;

function TDictionary<TKey, TValue>.FlatFind(const AItems: TItemsArray; const AKey: TKey;
  out AHash: UInt32): SizeInt;
begin
  AHash := TFlatKey<TKey>.Hash(AKey) or UInt32.GetSignMask;
  Result := FlatFindForHash(AItems, AKey, AHash);
end;

function TDictionary<TKey, TValue>.ComparerFindForHash(const AItems: TItemsArray; const AKey: TKey;
  AHash: UInt32): SizeInt;
var
  LItem: PItem;
  m: SizeInt;
begin
  m := Length(AItems);
  if m = 0 then
    Exit(-1);

  Result := AHash and (m - 1);
  LItem := @AItems[Result];
  repeat
    if (LItem.Hash and UInt32.GetSignMask) = 0 then
      Exit(not Result);
    if (LItem.Hash = AHash) and FEqualityComparer.Equals(AKey, LItem.Pair.Key) then
      Exit;
    Inc(Result);
    Inc(LItem);
    if Result = m then
    begin
      Result := 0;
      LItem := @AItems[0];
    end;
  until False;
end;

function TDictionary<TKey, TValue>.ComparerFind(const AKey: TKey; out AHash: UInt32): SizeInt;
begin
  AHash := UInt32(FEqualityComparer.GetHashCode(AKey)) or UInt32.GetSignMask;
  { the comparer may have changed the dictionary while hashing: read the table after it }
  Result := ComparerFindForHash(FItems, AKey, AHash);
end;

function TDictionary<TKey, TValue>.Find(const AKey: TKey; out AHash: UInt32): SizeInt;
begin
  if (GetTypeKind(TKey) in FlatKinds) and FFlat then
    Result := FlatFind(FItems, AKey, AHash)
  else
    Result := ComparerFind(AKey, AHash);
end;

function TDictionary<TKey, TValue>.FindForHash(const AItems: TItemsArray; const AKey: TKey;
  AHash: UInt32): SizeInt;
begin
  if (GetTypeKind(TKey) in FlatKinds) and FFlat then
    Result := FlatFindForHash(AItems, AKey, AHash)
  else
    Result := ComparerFindForHash(AItems, AKey, AHash);
end;

function TDictionary<TKey, TValue>.FindKey(const AKey: TKey): SizeInt;
var
  LHash: UInt32;
  LBase, LItem: PItem;
  m: SizeInt;
  LProbeHash: UInt32;
begin
  if GetTypeKind(TKey) in [tkUString, tkAString] then
  begin
    if not FFlat then
      Exit(ComparerFind(AKey, LHash));
    { Keep the string hash and probe in one body: passing the unused hash
      through nested inline out parameters spills lookup state to the stack. }
    if GetTypeKind(TKey) = tkUString then
      LProbeHash := TDefaultHashFactory.GetHashCode(@PUnicodeString(@AKey)^[1],
        Length(PUnicodeString(@AKey)^) * SizeOf(UnicodeChar), 0)
    else
      LProbeHash := TDefaultHashFactory.GetHashCode(@PAnsiString(@AKey)^[1], Length(PAnsiString(@AKey)^), 0);
    LProbeHash := LProbeHash or UInt32.GetSignMask;
    LBase := Pointer(FItems);
    m := Length(FItems);
    if m <> 0 then
    begin
      Result := LProbeHash and (m - 1);
      LItem := @LBase[Result];
      repeat
        if (LItem.Hash and UInt32.GetSignMask) = 0 then
          Exit(not Result);
        if LItem.Hash = LProbeHash then
        begin
          if GetTypeKind(TKey) = tkUString then
          begin
            if PUnicodeString(@AKey)^ = PUnicodeString(@LItem.Pair.Key)^ then Exit;
          end
          else if PAnsiString(@AKey)^ = PAnsiString(@LItem.Pair.Key)^ then Exit;
        end;
        Inc(Result);
        Inc(LItem);
        if Result = m then
        begin
          Result := 0;
          LItem := LBase;
        end;
      until False;
    end;
    Exit(-1);
  end
  else
    Result := Find(AKey, LHash);
end;

procedure TDictionary<TKey, TValue>.UpdateNotify;
begin
  FNotify := FNotifyOverride or Assigned(FOnKeyNotify) or Assigned(FOnValueNotify);
end;

procedure TDictionary<TKey, TValue>.SetOnKeyNotify(const AValue: TCollectionNotifyEvent<TKey>);
begin
  FOnKeyNotify := AValue;
  UpdateNotify;
end;

procedure TDictionary<TKey, TValue>.SetOnValueNotify(const AValue: TCollectionNotifyEvent<TValue>);
begin
  FOnValueNotify := AValue;
  UpdateNotify;
end;

procedure TDictionary<TKey, TValue>.KeyNotify(const AKey: TKey; ACollectionNotification: TCollectionNotification);
begin
  if Assigned(FOnKeyNotify) then
    FOnKeyNotify(Self, AKey, ACollectionNotification);
end;

procedure TDictionary<TKey, TValue>.ValueNotify(const AValue: TValue; ACollectionNotification: TCollectionNotification);
begin
  if Assigned(FOnValueNotify) then
    FOnValueNotify(Self, AValue, ACollectionNotification);
end;

procedure TDictionary<TKey, TValue>.PairNotify(const APair: TDictionaryPair;
  ACollectionNotification: TCollectionNotification);
begin
  if FNotify then
  begin
    KeyNotify(APair.Key, ACollectionNotification);
    ValueNotify(APair.Value, ACollectionNotification);
  end;
end;

procedure TDictionary<TKey, TValue>.SetValue(var AValue: TValue; const ANewValue: TValue);
var
  LOldValue: TValue;
begin
  if not FNotify then
  begin
    AValue := ANewValue;
    Exit;
  end;
  LOldValue := AValue;
  AValue := ANewValue;

  ValueNotify(LOldValue, cnRemoved);
  ValueNotify(ANewValue, cnAdded);
end;

procedure TDictionary<TKey, TValue>.UpdateItemsThreshold(ASize: SizeInt);
begin
  { load factor 3/4 }
  if ASize = $40000000 then
    FItemsThreshold := $40000001
  else
  begin
    FItemsThreshold := Pred(ASize - ASize shr 2);
    if FItemsThreshold < 0 then
      FItemsThreshold := 0;
  end;
end;

function TDictionary<TKey, TValue>.PrepareAddingItem: Boolean;
begin
  Result := False;
  if FItemsLength > FItemsThreshold then
  begin
    Rehash(Length(FItems) shl 1);
    Result := True;
  end
  else if FItemsThreshold = 0 then
  begin
    { the empty table, or one with a single free slot short of a threshold }
    if Length(FItems) = 0 then
      Rehash(8)
    else
      Rehash(Length(FItems) shl 1);
    Result := True;
  end
  else if FItemsLength = $40000001 then
    OutOfMemoryError;
end;

procedure TDictionary<TKey, TValue>.Rehash(ASizePow2: SizeInt);
var
  LNewItems: TItemsArray;
  LIndex, LLengthMask, I: SizeInt;
  LItem: PItem;
begin
  if ASizePow2 = Length(FItems) then
    Exit;
  if ASizePow2 < 0 then
    OutOfMemoryError;

  Inc(FVersion);
  LNewItems := nil;
  SetLength(LNewItems, ASizePow2);
  UpdateItemsThreshold(ASizePow2);
  LLengthMask := ASizePow2 - 1;

  for I := 0 to High(FItems) do
  begin
    LItem := @FItems[I];
    if (LItem.Hash and UInt32.GetSignMask) = 0 then
      Continue;

    LIndex := LItem.Hash and LLengthMask;
    while (LNewItems[LIndex].Hash and UInt32.GetSignMask) <> 0 do
      LIndex := (LIndex + 1) and LLengthMask;
    { Relocation of plain managed references transfers their existing owner.
      Custom management keeps the assignment path: it can execute user code. }
    if (IsManagedType(TKey) or IsManagedType(TValue)) and
      (not IsManagedType(TKey) or (GetTypeKind(TKey) in [tkAString, tkWString, tkUString, tkInterface, tkDynArray])) and
      (not IsManagedType(TValue) or (GetTypeKind(TValue) in [tkAString, tkWString, tkUString, tkInterface, tkDynArray])) then
    begin
      System.Move(LItem^, LNewItems[LIndex], SizeOf(TItem));
      FillChar(LItem^, SizeOf(TItem), 0);
    end
    else
      LNewItems[LIndex] := LItem^;
  end;

  FItems := LNewItems;
end;

function TDictionary<TKey, TValue>.DoAdd(const AKey: TKey; const AValue: TValue; AHash: UInt32;
  ABucketIndex: SizeInt): SizeInt;
var
  LItem: PItem;
begin
  if PrepareAddingItem then
    ABucketIndex := FindForHash(FItems, AKey, AHash);
  if ABucketIndex >= 0 then
    raise EListError.CreateRes(@SDuplicatesNotAllowed);

  Inc(FVersion);
  Result := not ABucketIndex;
  LItem := @FItems[Result];
  LItem.Hash := AHash;
  LItem.Pair.Key := AKey;
  LItem.Pair.Value := AValue;
  // FItemsLength is increased after the stores above: AKey and AValue may live in the table
  Inc(FItemsLength);

  PairNotify(LItem.Pair, cnAdded);
end;

function TDictionary<TKey, TValue>.DoRemove(AIndex: SizeInt; ACollectionNotification: TCollectionNotification): TValue;
var
  LItem: PItem;
  LKey: TKey;
  LLengthMask, LIndex, LGapIndex, LBucket: SizeInt;
begin
  LItem := @FItems[AIndex];
  Result := LItem.Pair.Value;
  LKey := LItem.Pair.Key;

  { backward shift: move each later item of the probe chain into the gap
    unless its home bucket lies cyclically in (gap, item] }
  Inc(FVersion);
  LItem.Hash := 0;
  LLengthMask := Length(FItems) - 1;
  LGapIndex := AIndex;
  LIndex := AIndex;
  repeat
    LIndex := (LIndex + 1) and LLengthMask;
    LItem := @FItems[LIndex];
    if (LItem.Hash and UInt32.GetSignMask) = 0 then
      Break;
    LBucket := LItem.Hash and LLengthMask;
    if not InCircularRange(LGapIndex, LBucket, LIndex) then
    begin
      FItems[LGapIndex] := LItem^;
      LItem.Hash := 0;
      LGapIndex := LIndex;
    end;
  until False;

  LItem := @FItems[LGapIndex];
  LItem.Hash := 0;
  LItem.Pair := Default(TPair<TKey, TValue>);
  Dec(FItemsLength);

  if FNotify then
  begin
    KeyNotify(LKey, ACollectionNotification);
    ValueNotify(Result, ACollectionNotification);
  end;
end;

procedure TDictionary<TKey, TValue>.Add(const AKey: TKey; const AValue: TValue);
var
  LHash: UInt32;
begin
  DoAdd(AKey, AValue, LHash, Find(AKey, LHash));
end;

procedure TDictionary<TKey, TValue>.Add(const APair: TPair<TKey, TValue>);
begin
  Add(APair.Key, APair.Value);
end;

procedure TDictionary<TKey, TValue>.AddOrSetValue(const AKey: TKey; const AValue: TValue);
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  LIndex := Find(AKey, LHash);
  if LIndex < 0 then
    DoAdd(AKey, AValue, LHash, LIndex)
  else if FNotify then
    SetValue(FItems[LIndex].Pair.Value, AValue)
  else
    FItems[LIndex].Pair.Value := AValue;
end;

function TDictionary<TKey, TValue>.TryAdd(const AKey: TKey; const AValue: TValue): Boolean;
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  LIndex := Find(AKey, LHash);
  Result := LIndex < 0;
  if Result then
    DoAdd(AKey, AValue, LHash, LIndex);
end;

procedure TDictionary<TKey, TValue>.Remove(const AKey: TKey);
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  LIndex := Find(AKey, LHash);
  if LIndex >= 0 then
    DoRemove(LIndex, cnRemoved);
end;

function TDictionary<TKey, TValue>.ExtractPair(const AKey: TKey): TPair<TKey, TValue>;
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  LIndex := Find(AKey, LHash);
  Result.Key := AKey;
  if LIndex < 0 then
    Result.Value := Default(TValue)
  else
    Result.Value := DoRemove(LIndex, cnExtracted);
end;

procedure TDictionary<TKey, TValue>.Clear;
const
  PREFETCH_DISTANCE = 8;
var
  LOldItems: TItemsArray;
  I: SizeInt;
begin
  Inc(FVersion);
  FItemsLength := 0;
  FItemsThreshold := 0;
  if not FNotify then
  begin
    FItems := nil;
    Exit;
  end;

  LOldItems := FItems;
  FItems := nil;
  for I := 0 to High(LOldItems) do
  begin
    { object values (TObjectDictionary frees them here): read the object a few slots ahead, its header is in a
      cache miss of its own - the slots run in hash order, not in the order the objects were allocated }
    if (GetTypeKind(TValue) = tkClass) and (I + PREFETCH_DISTANCE <= High(LOldItems)) then
      if (LOldItems[I + PREFETCH_DISTANCE].Hash and UInt32.GetSignMask) <> 0 then
        if PPointer(@LOldItems[I + PREFETCH_DISTANCE].Pair.Value)^ <> nil then
          Prefetch(PByte(PPointer(@LOldItems[I + PREFETCH_DISTANCE].Pair.Value)^)^);
    if (LOldItems[I].Hash and UInt32.GetSignMask) <> 0 then
      PairNotify(LOldItems[I].Pair, cnRemoved);
  end;
end;

procedure TDictionary<TKey, TValue>.TrimExcess;
begin
  SetCapacity(FItemsLength);
end;

class procedure TDictionary<TKey, TValue>.KeyNotFound(const AKey: TKey);
var
  LText: Rtti.TValue;
  LKey: TKey;
begin
  LKey := AKey;
  Rtti.TValue.Make(@LKey, TypeInfo(TKey), LText);
  raise EListError.CreateFmt(SDictionaryKeyNNNDoesNotExist, [LText.ToString]);
end;

function TDictionary<TKey, TValue>.GetItem(const AKey: TKey): TValue;
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  if (GetTypeKind(TKey) in FlatKinds) and FFlat then
    LIndex := FlatFind(FItems, AKey, LHash)
  else
    LIndex := ComparerFind(AKey, LHash);
  if LIndex < 0 then
    KeyNotFound(AKey);
  Result := FItems[LIndex].Pair.Value;
end;

procedure TDictionary<TKey, TValue>.SetItem(const AKey: TKey; const AValue: TValue);
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  if (GetTypeKind(TKey) in FlatKinds) and FFlat then
    LIndex := FlatFind(FItems, AKey, LHash)
  else
    LIndex := ComparerFind(AKey, LHash);
  if LIndex < 0 then
    raise EListError.CreateRes(@SItemNotFound);
  if FNotify then
    SetValue(FItems[LIndex].Pair.Value, AValue)
  else
    FItems[LIndex].Pair.Value := AValue;
end;

function TDictionary<TKey, TValue>.TryGetValue(const AKey: TKey; out AValue: TValue): Boolean;
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  if not (GetTypeKind(TKey) in FlatInlineKinds) then
    LIndex := FindKey(AKey)
  else if FFlat then
    LIndex := FlatFind(FItems, AKey, LHash)
  else
    LIndex := ComparerFind(AKey, LHash);
  Result := LIndex >= 0;
  if Result then
    AValue := FItems[LIndex].Pair.Value
  else
    AValue := Default(TValue);
end;

function TDictionary<TKey, TValue>.ContainsKey(const AKey: TKey): Boolean;
var
  LHash: UInt32;
begin
  if not (GetTypeKind(TKey) in FlatInlineKinds) then
    Result := FindKey(AKey) >= 0
  else if FFlat then
    Result := FlatFind(FItems, AKey, LHash) >= 0
  else
    Result := ComparerFind(AKey, LHash) >= 0;
end;

function TDictionary<TKey, TValue>.ContainsValue(const AValue: TValue): Boolean;
begin
  Result := ContainsValue(AValue, TEqualityComparer<TValue>.Default(TDefaultHashFactory));
end;

function TDictionary<TKey, TValue>.ContainsOrdinalValue(const AValue: TValue;
  const AEqualityComparer: IEqualityComparer<TValue>): Integer;
var
  I: SizeInt;
  LItem: PItem;
  LEquals: TOnEqualityComparison<TValue>;
  LCode: Pointer;
  LValue32: Cardinal;
  LValue64: QWord;
begin
  if AEqualityComparer = nil then
    Exit(-1);
  LEquals := AEqualityComparer.Equals;
  LCode := TMethod(LEquals).Code;
  if SizeOf(TValue) = 4 then
  begin
    if (LCode <> Pointer(@TEquals.Int32)) and (LCode <> Pointer(@TEquals.UInt32)) then
      Exit(-1);
    LValue32 := PCardinal(@AValue)^;
    for I := 0 to High(FItems) do
    begin
      LItem := @FItems[I];
      if (Ord(LValue32 = PCardinal(@LItem.Pair.Value)^) and (LItem.Hash shr 31)) <> 0 then
        Exit(1);
    end;
  end
  else
  begin
    if (LCode <> Pointer(@TEquals.Int64)) and (LCode <> Pointer(@TEquals.UInt64)) then
      Exit(-1);
    LValue64 := PQWord(@AValue)^;
    for I := 0 to High(FItems) do
    begin
      LItem := @FItems[I];
      if (Ord(LValue64 = PQWord(@LItem.Pair.Value)^) and (LItem.Hash shr 31)) <> 0 then
        Exit(1);
    end;
  end;
  Result := 0;
end;

function TDictionary<TKey, TValue>.ContainsValue(const AValue: TValue;
  const AEqualityComparer: IEqualityComparer<TValue>): Boolean;
var
  I: SizeInt;
  LOrdinalResult: Integer;
  LItem: PItem;
begin
  if (GetTypeKind(TValue) in [tkInteger, tkInt64, tkQWord]) and (SizeOf(TValue) in [4, 8]) then
  begin
    LOrdinalResult := ContainsOrdinalValue(AValue, AEqualityComparer);
    if LOrdinalResult >= 0 then
      Exit(LOrdinalResult <> 0);
  end;

  for I := 0 to High(FItems) do
  begin
    LItem := @FItems[I];
    if ((LItem.Hash and UInt32.GetSignMask) <> 0) and AEqualityComparer.Equals(AValue, LItem.Pair.Value) then
      Exit(True);
  end;
  Result := False;
end;

function TDictionary<TKey, TValue>.ToArray: TArray<TPair<TKey, TValue>>;
var
  LIndex, LCount: SizeInt;
  LItem: PItem;
begin
  Result := nil;
  SetLength(Result, FItemsLength);
  LCount := 0;
  for LIndex := 0 to High(FItems) do
  begin
    LItem := @FItems[LIndex];
    if (LItem.Hash and UInt32.GetSignMask) <> 0 then
    begin
      Result[LCount] := LItem.Pair;
      Inc(LCount);
    end;
  end;
end;

function TDictionary<TKey, TValue>.GetEnumerator: TPairEnumerator;
begin
  Result := TPairEnumerator.Create(Self);
end;

function TDictionary<TKey, TValue>.DoGetEnumerator: TEnumerator<TPair<TKey, TValue>>;
begin
  Result := TPairEnumerator.Create(Self);
end;

function TDictionary<TKey, TValue>.GetKeys: TKeyCollection;
begin
  if FKeys = nil then
    FKeys := TKeyCollection.Create(Self);
  Result := FKeys;
end;

function TDictionary<TKey, TValue>.GetValues: TValueCollection;
begin
  if FValues = nil then
    FValues := TValueCollection.Create(Self);
  Result := FValues;
end;

function TDictionary<TKey, TValue>.GetCapacity: SizeInt;
begin
  Result := Length(FItems);
end;

procedure TDictionary<TKey, TValue>.SetCapacity(ACapacity: SizeInt);
var
  LSize: SizeInt;
begin
  if ACapacity < FItemsLength then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);

  { Capacity is a number of items the table holds without growing (Delphi's
    contract: Create(N) followed by N adds never rehashes); the slot count
    is the power of two whose threshold covers it.  Capacity reads back as
    the slot count, as in Delphi. }
  if ACapacity = 0 then
  begin
    FItems := nil;
    FItemsThreshold := 0;
  end
  else
  begin
    LSize := 8;
    while (LSize - LSize shr 2 < ACapacity) and (LSize < $40000000) do
      LSize := LSize shl 1;
    Rehash(LSize);
  end;
end;

function TDictionary<TKey, TValue>.GetIsEmpty: Boolean;
begin
  Result := FItemsLength = 0;
end;

{ TObjectDictionary<TKey, TValue> }

constructor TObjectDictionary<TKey, TValue>.Create(AOwnerships: TDictionaryOwnerships);
begin
  Create(AOwnerships, 0, nil);
end;

constructor TObjectDictionary<TKey, TValue>.Create(AOwnerships: TDictionaryOwnerships; ACapacity: SizeInt);
begin
  Create(AOwnerships, ACapacity, nil);
end;

constructor TObjectDictionary<TKey, TValue>.Create(AOwnerships: TDictionaryOwnerships;
  const AComparer: IEqualityComparer<TKey>);
begin
  Create(AOwnerships, 0, AComparer);
end;

constructor TObjectDictionary<TKey, TValue>.Create(AOwnerships: TDictionaryOwnerships; ACapacity: SizeInt;
  const AComparer: IEqualityComparer<TKey>);
begin
  inherited Create(ACapacity, AComparer);
  FOwnerships := AOwnerships;
end;

procedure TObjectDictionary<TKey, TValue>.KeyNotify(const AKey: TKey; ACollectionNotification: TCollectionNotification);
begin
  inherited;
  if (doOwnsKeys in FOwnerships) and (ACollectionNotification = cnRemoved) then
    TObject((@AKey)^).Free;
end;

procedure TObjectDictionary<TKey, TValue>.ValueNotify(const AValue: TValue;
  ACollectionNotification: TCollectionNotification);
begin
  inherited;
  if (doOwnsValues in FOwnerships) and (ACollectionNotification = cnRemoved) then
    TObject((@AValue)^).Free;
end;

{ THashSet<T>.THashSetEnumerator }

constructor THashSet<T>.THashSetEnumerator.Create(ASet: THashSet<T>);
begin
  inherited Create;
  FSet := ASet;
  FIndex := -1;
  FVersion := ASet.FVersion;
end;

function THashSet<T>.THashSetEnumerator.GetCurrent: T;
begin
  Result := FSet.FItems[FIndex].Item;
end;

function THashSet<T>.THashSetEnumerator.DoGetCurrent: T;
begin
  Result := GetCurrent;
end;

function THashSet<T>.THashSetEnumerator.MoveNext: Boolean;
var
  LLength: SizeInt;
begin
  if FVersion <> FSet.FVersion then
    RaiseCollectionChanged;
  LLength := Length(FSet.FItems);
  repeat
    Inc(FIndex);
    if FIndex >= LLength then
      Exit(False);
  until (FSet.FItems[FIndex].Hash and UInt32.GetSignMask) <> 0;
  Result := True;
end;

function THashSet<T>.THashSetEnumerator.DoMoveNext: Boolean;
begin
  Result := MoveNext;
end;

{ THashSet<T> }

constructor THashSet<T>.Create;
begin
  Create(IEqualityComparer<T>(nil));
end;

constructor THashSet<T>.Create(const AComparer: IEqualityComparer<T>);
var
  LDefault: Pointer;
begin
  inherited Create;
  if AComparer = nil then
    FComparer := TEqualityComparer<T>.Default(TDefaultHashFactory)
  else
    FComparer := AComparer;
  if TFlatKey<T>.IsFlatKind then
  begin
    LDefault := FDefaultComparer;
    if LDefault = nil then
    begin
      LDefault := Pointer(TEqualityComparer<T>.Default(TDefaultHashFactory));
      FDefaultComparer := LDefault;
    end;
    FFlat := Pointer(FComparer) = LDefault;
  end;
end;

constructor THashSet<T>.Create(ACollection: TEnumerable<T>);
begin
  Create(ACollection, nil);
end;

constructor THashSet<T>.Create(ACollection: TEnumerable<T>; const AComparer: IEqualityComparer<T>);
begin
  Create(AComparer);
  if ACollection <> nil then
    AddRange(ACollection);
end;

destructor THashSet<T>.Destroy;
begin
  Clear;
  inherited;
end;

function THashSet<T>.FindForHash(const AItems: TItemsArray; const AValue: T; AHash: UInt32): SizeInt;
var
  LItem: PItem;
  m: SizeInt;
begin
  m := Length(AItems);
  if m = 0 then
    Exit(-1);

  Result := AHash and (m - 1);
  LItem := @AItems[Result];
  repeat
    if (LItem.Hash and UInt32.GetSignMask) = 0 then
      Exit(not Result);
    if LItem.Hash = AHash then
      if (GetTypeKind(T) in TFlatKey<T>.Kinds) and FFlat then
      begin
        if TFlatKey<T>.Same(AValue, LItem.Item) then
          Exit;
      end
      else if FComparer.Equals(AValue, LItem.Item) then
        Exit;
    Inc(Result);
    Inc(LItem);
    if Result = m then
    begin
      Result := 0;
      LItem := @AItems[0];
    end;
  until False;
end;

function THashSet<T>.Find(const AValue: T; out AHash: UInt32): SizeInt;
begin
  if (GetTypeKind(T) in TFlatKey<T>.Kinds) and FFlat then
    AHash := TFlatKey<T>.Hash(AValue) or UInt32.GetSignMask
  else
    AHash := UInt32(FComparer.GetHashCode(AValue)) or UInt32.GetSignMask;
  { the comparer may have changed the set while hashing: probe the table as it is now }
  Result := FindForHash(FItems, AValue, AHash);
end;

procedure THashSet<T>.UpdateThreshold(ASize: SizeInt);
begin
  { load factor 3/4 }
  if ASize = $40000000 then
    FThreshold := $40000001
  else
  begin
    FThreshold := Pred(ASize - ASize shr 2);
    if FThreshold < 0 then
      FThreshold := 0;
  end;
end;

procedure THashSet<T>.Rehash(ASizePow2: SizeInt);
var
  LNewItems: TItemsArray;
  LIndex, LMask, I: SizeInt;
  LItem: PItem;
begin
  if ASizePow2 = Length(FItems) then
    Exit;
  if ASizePow2 < 0 then
    OutOfMemoryError;

  Inc(FVersion);
  LNewItems := nil;
  SetLength(LNewItems, ASizePow2);
  UpdateThreshold(ASizePow2);
  LMask := ASizePow2 - 1;

  for I := 0 to High(FItems) do
  begin
    LItem := @FItems[I];
    if (LItem.Hash and UInt32.GetSignMask) = 0 then
      Continue;
    LIndex := LItem.Hash and LMask;
    while (LNewItems[LIndex].Hash and UInt32.GetSignMask) <> 0 do
      LIndex := (LIndex + 1) and LMask;
    { plain managed references move with their owner; custom management keeps the assignment }
    if IsManagedType(T) and (GetTypeKind(T) in [tkAString, tkWString, tkUString, tkInterface, tkDynArray]) then
    begin
      System.Move(LItem^, LNewItems[LIndex], SizeOf(TItem));
      FillChar(LItem^, SizeOf(TItem), 0);
    end
    else
      LNewItems[LIndex] := LItem^;
  end;

  FItems := LNewItems;
end;

function THashSet<T>.Add(const AValue: T): Boolean;
var
  LIndex: SizeInt;
  LHash: UInt32;
  LItem: PItem;
begin
  LIndex := Find(AValue, LHash);
  if LIndex >= 0 then
    Exit(False);

  if FCount > FThreshold then
  begin
    Rehash(Length(FItems) shl 1);
    LIndex := FindForHash(FItems, AValue, LHash);
  end
  else if FThreshold = 0 then
  begin
    if Length(FItems) = 0 then
      Rehash(8)
    else
      Rehash(Length(FItems) shl 1);
    LIndex := FindForHash(FItems, AValue, LHash);
  end;

  LItem := @FItems[not LIndex];
  LItem.Hash := LHash;
  LItem.Item := AValue;
  Inc(FVersion);
  Inc(FCount);
  Notify(LItem.Item, cnAdded);
  Result := True;
end;

function THashSet<T>.AddRange(const AValues: array of T): Boolean;
var
  LValue: T;
begin
  Result := True;
  for LValue in AValues do
    Result := Add(LValue) and Result;
end;

function THashSet<T>.AddRange(const AEnumerable: IEnumerable<T>): Boolean;
var
  LValue: T;
begin
  Result := True;
  for LValue in AEnumerable do
    Result := Add(LValue) and Result;
end;

function THashSet<T>.AddRange(AEnumerable: TEnumerable<T>): Boolean;
var
  LValue: T;
begin
  Result := True;
  for LValue in AEnumerable do
    Result := Add(LValue) and Result;
end;

procedure THashSet<T>.DoRemove(AIndex: SizeInt; AAction: TCollectionNotification);
var
  LItem: PItem;
  LValue: T;
  LMask, LIndex, LGapIndex, LBucket: SizeInt;
begin
  LItem := @FItems[AIndex];
  LValue := LItem.Item;

  { backward shift: move each later item of the probe chain into the gap
    unless its home bucket lies cyclically in (gap, item] }
  Inc(FVersion);
  LItem.Hash := 0;
  LMask := Length(FItems) - 1;
  LGapIndex := AIndex;
  LIndex := AIndex;
  repeat
    LIndex := (LIndex + 1) and LMask;
    LItem := @FItems[LIndex];
    if (LItem.Hash and UInt32.GetSignMask) = 0 then
      Break;
    LBucket := LItem.Hash and LMask;
    if not InCircularRange(LGapIndex, LBucket, LIndex) then
    begin
      FItems[LGapIndex] := LItem^;
      LItem.Hash := 0;
      LGapIndex := LIndex;
    end;
  until False;

  LItem := @FItems[LGapIndex];
  LItem.Hash := 0;
  LItem.Item := Default(T);
  Dec(FCount);
  Notify(LValue, AAction);
end;

function THashSet<T>.Remove(const AValue: T): Boolean;
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  LIndex := Find(AValue, LHash);
  Result := LIndex >= 0;
  if Result then
    DoRemove(LIndex, cnRemoved);
end;

function THashSet<T>.Extract(const AValue: T): T;
var
  LIndex: SizeInt;
  LHash: UInt32;
begin
  LIndex := Find(AValue, LHash);
  if LIndex < 0 then
    Exit(Default(T));
  Result := FItems[LIndex].Item;
  DoRemove(LIndex, cnExtracted);
end;

procedure THashSet<T>.Clear;
var
  LOldItems: TItemsArray;
  I: SizeInt;
begin
  LOldItems := FItems;
  Inc(FVersion);
  FItems := nil;
  FCount := 0;
  FThreshold := 0;
  { a descendant may override Notify: every removed item is reported, handler or not }
  for I := 0 to High(LOldItems) do
    if (LOldItems[I].Hash and UInt32.GetSignMask) <> 0 then
      Notify(LOldItems[I].Item, cnRemoved);
end;

function THashSet<T>.Contains(const AValue: T): Boolean;
var
  LHash: UInt32;
begin
  Result := Find(AValue, LHash) >= 0;
end;

procedure THashSet<T>.UnionWith(AOther: TEnumerable<T>);
var
  LValue: T;
begin
  for LValue in AOther.ToArray do
    Add(LValue);
end;

procedure THashSet<T>.IntersectWith(AOther: THashSet<T>);
var
  LValue: T;
begin
  if AOther = Self then
    Exit;
  for LValue in ToArray do
    if not AOther.Contains(LValue) then
      Remove(LValue);
end;

procedure THashSet<T>.ExceptWith(AOther: TEnumerable<T>);
var
  LValue: T;
begin
  if AOther = Self then
  begin
    Clear;
    Exit;
  end;
  for LValue in AOther.ToArray do
    Remove(LValue);
end;

procedure THashSet<T>.SymmetricExceptWith(AOther: TEnumerable<T>);
var
  LValue: T;
begin
  if AOther = Self then
  begin
    Clear;
    Exit;
  end;
  for LValue in AOther.ToArray do
    if not Remove(LValue) then
      Add(LValue);
end;

procedure THashSet<T>.Notify(const AItem: T; AAction: TCollectionNotification);
begin
  if Assigned(FOnNotify) then
    FOnNotify(Self, AItem, AAction);
end;

function THashSet<T>.GetCapacity: SizeInt;
begin
  Result := Length(FItems);
end;

procedure THashSet<T>.SetCapacity(AValue: SizeInt);
var
  LSize: SizeInt;
begin
  if AValue < FCount then
    raise EArgumentOutOfRangeException.CreateRes(@SArgumentOutOfRange);
  { Capacity: the items the set holds without growing }
  if AValue = 0 then
  begin
    FItems := nil;
    FThreshold := 0;
  end
  else
  begin
    LSize := 8;
    while (LSize - LSize shr 2 < AValue) and (LSize < $40000000) do
      LSize := LSize shl 1;
    Rehash(LSize);
  end;
end;

procedure THashSet<T>.TrimExcess;
begin
  SetCapacity(FCount);
end;

function THashSet<T>.ToArray: TArray<T>;
var
  LIndex, LCount: SizeInt;
  LItem: PItem;
begin
  Result := nil;
  SetLength(Result, FCount);
  LCount := 0;
  for LIndex := 0 to High(FItems) do
  begin
    LItem := @FItems[LIndex];
    if (LItem.Hash and UInt32.GetSignMask) <> 0 then
    begin
      Result[LCount] := LItem.Item;
      Inc(LCount);
    end;
  end;
end;

function THashSet<T>.GetEnumerator: THashSetEnumerator;
begin
  Result := THashSetEnumerator.Create(Self);
end;

function THashSet<T>.DoGetEnumerator: TEnumerator<T>;
begin
  Result := THashSetEnumerator.Create(Self);
end;

end.
