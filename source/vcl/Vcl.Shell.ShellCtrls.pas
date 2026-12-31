unit Vcl.Shell.ShellCtrls;

{ merged (tools\vclport\merge_units.py): Vcl.Shell.ShellCtrls, SCShellCore, SCShellListView, SCShellTreeView, SCShellTreeComboBox }
{ Delphi's Vcl.Shell.ShellCtrls names the platform uses, for MoonCompiler (FPC):
  TShellFolder, one item of the shell namespace as Delphi models it - its
  item ID relative to the parent and absolute, and the IShellFolder it was
  created with (the parent's: display name and attributes are asked of it).
  The VCL's shell controls themselves are not here; SC has its own. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.ShlObj,
  SysUtils,
  Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.D2D1,
  Winapi.ShellAPI,
  Winapi.CommCtrl,
  System.Async,
  Vcl.Direct2D,
  System.UITypes,
  Vcl.WinControls,
  Vcl.ListView,
  Vcl.PropertyTypes,
  Vcl.TreeView,
  Vcl.ButtonEdit;
{$ENDREGION}

{ ---- Vcl.Shell.ShellCtrls ---- }


type
  TShellFolder = class
  private
    FParent: TShellFolder;
    FPIDL: PItemIDList;
    FFullPIDL: PItemIDList;
    FShellFolder: IShellFolder;
    function GetParentShellFolder: IShellFolder;
    function GetDisplayName: string;
    function GetPathName: string;
    function GetIsFolder: Boolean;
  public
    { ID is relative to AParent (absolute when AParent is nil); it is copied }
    constructor Create(AParent: TShellFolder; ID: PItemIDList; SF: IShellFolder);
    destructor Destroy; override;
    property AbsoluteID: PItemIDList read FFullPIDL;
    property RelativeID: PItemIDList read FPIDL;
    property Parent: TShellFolder read FParent;
    property ShellFolder: IShellFolder read FShellFolder;
    property ParentShellFolder: IShellFolder read GetParentShellFolder;
    property DisplayName: string read GetDisplayName;
    property PathName: string read GetPathName;
    property IsFolder: Boolean read GetIsFolder;
  end;


{ ---- SCShellCore ---- }


type
  /// <summary>
  ///   Special classification of shell items (used for display filtering in an Explorer-like tree).
  ///   Only children of the desktop root are classified as sikThisPC/sikNetwork etc.;
  ///   ordinary file system folders and files are sikNormal.
  /// </summary>
  TShellItemKind = (
    sikNormal,
    sikThisPC,
    sikNetwork,
    sikLinux,
    sikRecycleBin,
    sikControlPanel,
    sikQuickAccess,
    sikOther
  );

  /// <summary>
  ///   Lightweight node for one shell item.
  ///   Holds DisplayName, PathName, IsFolder, SysIconIndex, Size, Modified, TypeName and
  ///   AbsoluteID (absolute PIDL, owned by this node).
  /// </summary>
  TShellNode = class
  private
    FAbsoluteID: PItemIDList;
    FDisplayName: string;
    FIsFolder: Boolean;
    FModified: TDateTime;
    FPathName: string;
    FSize: Int64;
    FSpecialKind: TShellItemKind;
    FSysIconIndex: Integer;
    FSysIconResolved: Boolean;
    FTypeName: string;

    function GetSysIconIndex: Integer;
  public
    destructor Destroy; override;
    /// <summary>Absolute PIDL. Owned by this node and freed with CoTaskMemFree on destruction.</summary>
    property AbsoluteID: PItemIDList read FAbsoluteID;
    /// <summary>Name shown by the shell.</summary>
    property DisplayName: string read FDisplayName;
    /// <summary>Whether it is a folder.</summary>
    property IsFolder: Boolean read FIsFolder;
    /// <summary>Special classification (This PC, Network, Linux, Recycle Bin etc.). sikNormal for ordinary
/// items.</summary>
    property SpecialKind: TShellItemKind read FSpecialKind;
    /// <summary>File modification time. 0 for folders or if the information lookup failed.</summary>
    property Modified: TDateTime read FModified;
    /// <summary>Raw parsing name. Full path ("C:\...") for file system items, "::{GUID}" for virtual folders. Can be
/// reparsed with ParseDisplayName.</summary>
    property PathName: string read FPathName;
    /// <summary>File size (bytes). -1 for folders or if the lookup failed.</summary>
    property Size: Int64 read FSize;
    /// <summary>Icon index in the system image list.</summary>
    /// <remarks>
    ///   Warning: asked of the shell and cached when first read. Icons are needed only for rows visible on
    ///   screen, and looking them all up at enumeration would pay that whole cost just to open one folder. A list
    ///   usually shows only a few dozen rows.
    /// </remarks>
    property SysIconIndex: Integer read GetSysIconIndex;
    /// <summary>File type name returned by the shell (e.g. "텍스트 문서").</summary>
    property TypeName: string read FTypeName;
  end;

/// <summary>Enumerates the child shell items of the APath path (the Desktop root if '').</summary>
/// <param name="APath">Folder path to enumerate. If empty, the desktop root is used.</param>
/// <param name="AIncludeFiles">True includes files too, False folders only.</param>
/// <returns>
///   List owning TShellNode, sorted folders first then by name.
///   The caller must Free it.
/// </returns>
function EnumShellChildren(const APath: string; AIncludeFiles: Boolean): TObjectList<TShellNode>;

type
  /// <summary>Callback receiving the result of <see cref="EnumShellChildrenAsync"/>. Called on the main
/// thread.</summary>
  /// <remarks>
  ///   Warning: do not <c>Free</c> the list: the calling side frees it after the callback returns.
  ///   If you hand nodes over to a control, lower <c>OwnsObjects := False</c> just as with the synchronous version
  ///   and move them.
  /// </remarks>
  TShellEnumDoneProc = reference to procedure(AItems: TObjectList<TShellNode>);

/// <summary>
///   Runs <see cref="EnumShellChildren"/> on a worker thread and passes the result to
///   <paramref name="AOnDone"/> on the main thread. The UI does not freeze while a folder is opening.
/// </summary>
/// <param name="APath">Folder path to enumerate. If empty, the desktop root.</param>
/// <param name="AIncludeFiles">True includes files too, False folders only.</param>
/// <param name="AAlive">
///   Liveness flag of the requesting control. If the control lowers <c>Alive := False</c> in its destructor, the
///   result is discarded (with <c>nil</c> it is not checked).
/// </param>
/// <param name="AOnDone">Callback to receive the result. Called exactly once on the main thread.</param>
/// <remarks>
///   Warning: why the whole enumeration goes into the worker: what is expensive is not our code but the
///   per-item shell COM calls (<c>GetDisplayNameOf</c>, type names, attributes); our code is a small
///   fraction. There is no way to make it faster, so moving it off the UI thread is the only cure.
///   <para>Warning: PIDLs and <c>IShellFolder</c> do not cross threads: the worker opens an apartment,
///   finishes binding, enumeration and sorting inside it, then passes only <see cref="TShellNode"/> (just strings
///   and PIDL copies, so safe to pass).</para>
///   <para>Warning: this function frees the result list after the callback returns. It is freed when
///   discarded too (flag lowered), so there is no leak.</para>
/// </remarks>
procedure EnumShellChildrenAsync(const APath: string; AIncludeFiles: Boolean;
  const AAlive: IAliveToken; const AOnDone: TShellEnumDoneProc);

/// <summary>
///   Returns the parsing name of the immediate parent in the shell namespace.
///   Empty string if there is nowhere to go up (the desktop root or directly below it).
/// </summary>
/// <param name="APath">Parsing name of the current folder. A full path or <c>"::{GUID}"</c>.</param>
/// <returns>Parsing name of the parent. Empty if the parent is the desktop or parsing fails.</returns>
/// <remarks>
///   Warning: do not cut the path string: the parent of <c>"C:\"</c> is not an upper path but
///   This PC, whose parent is the desktop. <c>TPath.GetDirectoryName</c> gives an empty string for
///   <c>"C:\"</c>, so going up with that value skips This PC and goes up two levels
///   (<c>C:\Users</c> → <c>C:\</c> → desktop).
///   <para>So only the last SHITEMID of the absolute PIDL is removed to get the parent: in virtual folders,
///   drives and libraries this is one level, the same as Explorer.</para>
/// </remarks>
function ShellParentOf(const APath: string): string;

/// <summary>
///   Opens a shell item with the default action (same as double-clicking in Explorer): documents open with the
///   associated program, executables run.
/// </summary>
/// <remarks>
///   Warning: this actually runs programs. Callers call it only from an explicit user action
///   (double-click, menu selection), and in a control put it behind an opt-in property.
/// </remarks>
/// <param name="APath">Full path of a file or folder. Virtual folders ("::{GUID}") cannot be opened.</param>
/// <returns>True if the shell accepted the execution.</returns>
function ShellExecuteItem(const APath: string): Boolean;

/// <summary>
///   Shows the Windows default context menu of a shell item at screen coordinates and runs the command the
///   user picks (the same list as Explorer: open, send to, properties, delete etc.).
/// </summary>
/// <remarks>
///   Warning: the menu contains hard to undo commands such as delete and rename.
///   In a control put it behind an opt-in property and keep the default off.
/// </remarks>
/// <param name="AOwner">Window handle owning the menu. Nothing is done if 0.</param>
/// <param name="APath">Target path.</param>
/// <param name="AX">Screen X coordinate.</param>
/// <param name="AY">Screen Y coordinate.</param>
/// <returns>True if the menu appeared (regardless of whether a command was picked).</returns>
function ShowShellContextMenu(AOwner: HWND; const APath: string; AX, AY: Integer): Boolean;

/// <summary>
///   Returns the system image list handle.
///   Gets the global image list managed by Windows with the SHGFI_SYSICONINDEX flag of SHGetFileInfo. The returned
///   handle is owned by the system and is not freed.
/// </summary>
/// <param name="ALarge">True for the 32×32 large icon list, False for the 16×16 small one.</param>
/// <returns>System image list handle. 0 on failure.</returns>
function SystemImageList(ALarge: Boolean): HIMAGELIST;

/// <summary>
///   Returns the system icon index (argument of TShellIconCache.IconBitmap) decided by name alone. The file need not
///   exist. The shell is asked only once per extension. Call it on the main thread.
/// </summary>
function FileIconIndex(const AFileName: string; AFolder: Boolean): Integer;

/// <summary>
///   Returns the system icon index of a file or folder on disk. Programs and shortcuts get their own icon.
///   A nonexistent file is the same as FileIconIndex.
/// </summary>
function DiskIconIndex(const AFileName: string): Integer;

type
  /// <summary>
  ///   Cache of shell icon D2D bitmaps. Tree and list controls hold one per control.
  ///   On device loss, empty the cache with Invalidate and it is regenerated automatically at the next render.
  /// </summary>
  TShellIconCache = class
private
  FCache: TDictionary<Int64, ID2D1Bitmap>;
public
  constructor Create;
  destructor Destroy; override;
  /// <summary>
  ///   Returns the D2D bitmap for a system icon index and size.
  ///   Returns at once on a cache hit. On a miss, converts via ImageList_GetIcon → WIC and caches.
  ///   A failed conversion (nil) is cached too, to avoid repeated attempts on the same key.
  /// </summary>
  /// <param name="ASysIconIndex">Icon index in the system image list.</param>
  /// <param name="ASizePx">Requested size (pixels). Chooses the system image list matching the size (small 16,
  /// large 32, extra large 48, jumbo 256) so it is sharp at high DPI.</param>
  /// <param name="AD2D">D2D canvas used to create the bitmap.</param>
  /// <returns>D2D bitmap. nil if conversion failed or nil is stored in the cache.</returns>
  function IconBitmap(ASysIconIndex, ASizePx: Integer; AD2D: TD2DCanvas): ID2D1Bitmap;
  /// <summary>
  ///   Empties the whole cache. Call after D2D device loss (render target recreation).
  /// </summary>
  procedure Invalidate;
end;

resourcestring
  SShellCoreEnumFailedFormat = '셸 열거 실패: %s (%s: %s)';


{ ---- SCShellListView ---- }


type
  /// <summary>
  ///   D2D list control showing shell folder contents.
  ///   Extends TListView with system icons, entering folders by double-click, and a detail view of four columns
  ///   name/size/type/modified date.
  ///   When RootFolder changes, child items are enumerated with EnumShellChildren.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TShellListView = class(TListView)
  private
    FIconCache: TShellIconCache;
    FLastDeviceGen: Cardinal;
    FAllowExecute: Boolean;
    FAllowShellMenu: Boolean;
    FFileMask: string;
    FNameFilter: string;
    FRootFolder: string;
    FShowFiles: Boolean;
    FShowFolders: Boolean;
    FShowParentItem: Boolean;
    { Whether the <c>..</c> row was actually output: not output if the root has no parent, even when turned on. }
    FHasParentRow: Boolean;
    { Folder icon index for the <c>..</c> row. Asked of the shell once on first use (-1 means not yet). }
    FParentIconIndex: Integer;
    FAsyncLoad: Boolean;
    { Whether this control is still alive: read when the worker's result comes back. }
    FAlive: IAliveToken;
    { Request serial number. Used to discard old results arriving late. }
    FLoadGen: Integer;
    FLoading: Boolean;
    { All items of the last enumerated folder (including filtered ones) with that folder and condition. If only the
      filter changes, these are refiltered without rereading the disk. The items' Data only point to nodes here. }
    FAllNodes: TObjectList<TShellNode>;
    FNodesFolder: string;
    FNodesShowFiles: Boolean;
    FNodesValid: Boolean;

    FOnFolderChanged: TNotifyEvent;
    FOnLoaded: TNotifyEvent;

    /// <summary>Moves the enumeration result into items (common path for sync and async).</summary>
    procedure FillItems(AKids: TObjectList<TShellNode>);
    /// <summary>Filters the held enumeration result with the current filter and outputs items.</summary>
    procedure BuildItemsFromNodes;
    /// <summary>The filter changed: if the enumeration result belongs to the current folder only refilter, otherwise
/// read again.</summary>
    procedure RefilterItems;
    /// <summary>Whether the name matches one of the FileMask patterns.</summary>
    function  MatchesMask(const AName: string): Boolean;
    procedure ReloadItems;
    procedure SetFileMask(const AValue: string);
    procedure SetNameFilter(const AValue: string);
    procedure SetRootFolder(const AValue: string);
    procedure SetShowFiles(AValue: Boolean);
    procedure SetShowFolders(AValue: Boolean);
    procedure SetShowParentItem(AValue: Boolean);
    { Whether the current root has a parent to go up to (a file system folder that is not a drive root). }
    function  HasParentFolder: Boolean;
    /// <summary>If the four columns made by the constructor (name, size, type, modified) are unchanged, they are not
/// written to the form file.</summary>
    /// <remarks>Warning: column titles come from language keys, so writing them would store screen text that does
    /// not follow a language change.</remarks>
    function  IsColumnsStored: Boolean;
  protected
    /// <summary>
    ///   Returns the system icon D2D bitmap for an item index.
    ///   Requests 32px if ViewStyle is lvsLargeIcon, else 16px (96DPI based).
    ///   The cache is invalidated automatically when a change of D2D instance (device loss) is detected.
    /// </summary>
    /// <param name="AIndex">Item index (0-based).</param>
    /// <returns>D2D icon bitmap. nil if the lookup fails or D2D is not ready.</returns>
    function  ItemIconBitmap(AIndex: Integer): ID2D1Bitmap; override;
    /// <summary>
    ///   Handles item double-click. If the selected item is a folder, changes RootFolder to enter it;
    ///   if a file, calls inherited so the OnItemDblClick event fires normally.
    /// </summary>
    procedure DblClick; override;
    /// <summary>
    ///   Handles right-click. If <c>AllowShellMenu</c> is on and the selected item is a real path, shows the Windows
    ///   default context menu.
    /// </summary>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Fires <see cref="OnLoaded"/> when loading the list is finished.</summary>
    procedure DoLoaded; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Full path of the selected item. Empty string if nothing is selected or it is not a shell node.
    /// </summary>
    function  SelectedPath: string;

    /// <summary>
    ///   Full paths of all selected items. At most one if <c>MultiSelect</c> is off.
    /// </summary>
    /// <returns>Path array. Folders are included too, so the caller filters.</returns>
    function  SelectedPaths: TArray<string>;

    /// <summary>
    ///   Goes to the parent folder. Does nothing if already at the top.
    /// </summary>
    procedure GoUp;

    /// <summary>
    ///   Rereads the current folder (refresh after files changed externally).
    /// </summary>
    procedure RefreshFolder;
    /// <summary>
    ///   Whether the current folder is being read on a worker thread (can be <c>True</c> only when
    ///   <see cref="AsyncLoad"/> is on).
    /// </summary>
    /// <remarks>
    ///   Warning: while loading, the list is empty: leaving the old folder's contents would make a user who
    ///   already moved elsewhere read them as the current folder. Check this value before asking "how many".
    /// </remarks>
    property Loading: Boolean read FLoading;
    /// <summary>
    ///   Occurs after the current folder (<see cref="RootFolder"/>) has changed.
    /// </summary>
    /// <remarks>Also occurs when entering a folder by double-click or going up with <see cref="GoUp"/>.</remarks>
    property OnFolderChanged: TNotifyEvent read FOnFolderChanged write FOnFolderChanged;
    /// <summary>Occurs when loading the list is finished (both sync and async).</summary>
    /// <remarks>
    ///   Warning: if <see cref="AsyncLoad"/> is on, the list is empty when the <see cref="RootFolder"/>
    ///   assignment returns. Count or select items in this event.
    /// </remarks>
    property OnLoaded: TNotifyEvent read FOnLoaded write FOnLoaded;
  published
    property Columns stored IsColumnsStored;
    /// <summary>
    ///   File patterns to show. Several with semicolons (<c>*.txt;*.md</c>). If empty, all are shown.
    /// </summary>
    /// <remarks>
    ///   Folders are always visible regardless of this value: filtering them out would make navigation impossible.
    /// </remarks>
    property FileMask: string read FFileMask write SetFileMask;

    /// <summary>
    ///   Shows only items whose name contains this text (case-insensitive). If empty, all.
    /// </summary>
    /// <remarks>
    ///   Applied together (AND) with <see cref="FileMask"/>, so you can search while keeping the type filter.
    ///   It applies to folders too (the same feel as Explorer search).
    /// </remarks>
    property NameFilter: string read FNameFilter write SetNameFilter;

    /// <summary>
    ///   Whether double-clicking a file runs it with the associated program (default False).
    ///   Warning: turning it on actually runs programs, so use it only on screens that intend it.
    ///   Entering folders by double-click works regardless of this value.
    /// </summary>
    property AllowExecute: Boolean read FAllowExecute write FAllowExecute default False;

    /// <summary>
    ///   Whether right-click shows the Windows default context menu (default False).
    ///   Warning: the menu includes delete and rename. That is why the default is off.
    /// </summary>
    property AllowShellMenu: Boolean read FAllowShellMenu write FAllowShellMenu default False;

    /// <summary>
    ///   Whether folders are read on a worker thread (default <c>True</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: what is expensive is not our code but shell COM (<c>GetDisplayNameOf</c>, type names,
    ///   attributes); our code is a small fraction. It cannot be made faster, so moving it off the UI thread
    ///   is the cure.
    ///   On network drives it takes seconds, so without this the window simply freezes.
    ///   <para>Warning: when on, the list is empty when the <see cref="RootFolder"/> assignment returns.
    ///   Move code that counts or selects items right after to <see cref="OnLoaded"/>; otherwise it looks like "I
    ///   opened the folder and there is nothing".</para>
    ///   <para>If another folder is requested while loading, the late old result is discarded (told by serial
    ///   number). When folders are clicked quickly in succession, the previous folder's contents do not overwrite
    ///   later.</para>
    /// </remarks>
    property AsyncLoad: Boolean read FAsyncLoad write FAsyncLoad default True;

    /// <summary>
    ///   Shell folder path to show. The desktop root if empty.
    ///   Changing it refreshes the item list automatically.
    ///   Setting the same path again does not refresh (prevents circular refresh).
    /// </summary>
    property RootFolder: string read FRootFolder write SetRootFolder;
    /// <summary>
    ///   If True (default), files are shown too; if False, only folders.
    ///   Changing it refreshes the list automatically.
    /// </summary>
    property ShowFiles: Boolean read FShowFiles write SetShowFiles default True;
    /// <summary>
    ///   If True (default), subfolders are shown too. Changing it refreshes the list automatically.
    /// </summary>
    /// <remarks>
    ///   Warning: when off, you cannot move between folders with this control alone: the folder to
    ///   double-click into is not in the list. It is for a layout with a folder tree beside it and files only
    ///   in the list (on a screen without such a pair, there is no way but <see cref="GoUp"/>).
    /// </remarks>
    property ShowFolders: Boolean read FShowFolders write SetShowFolders default True;
    /// <summary>
    ///   Whether to put a <c>..</c> row going to the parent folder at the front of the list. Default False.
    /// </summary>
    /// <remarks>
    ///   Warning: it is for screens with <see cref="ShowFolders"/> off: without folders in the list there is
    ///   nowhere to go up by double-click, and the way to call <see cref="GoUp"/> disappears from the screen.
    ///   <para>Warning: even when on, it is not output if there is nowhere to go up: a lone <c>..</c> on a
    ///   drive root or virtual folder would do nothing when pressed.</para>
    ///   <para>Warning: this row is not a shell node (<c>Data</c> is <c>nil</c>). <see cref="SelectedPath"/> and
    ///   <see cref="SelectedPaths"/> therefore skip it automatically.</para>
    /// </remarks>
    property ShowParentItem: Boolean read FShowParentItem write SetShowParentItem default False;
  end;


{ ---- SCShellTreeView ---- }


type
  TShellTreeView = class;

  /// <summary>
  ///   Group property for showing the special nodes of the desktop root (Linux/mobile devices/network).
  ///   Values are delegated to the fields and setters of the owning tree.
  /// </summary>
  TShellVisibility = class(TProperty)
  private
    FTree: TShellTreeView;

    function  GetShowLinux: Boolean;
    function  GetShowMobileDevices: Boolean;
    function  GetShowNetwork: Boolean;
    procedure SetShowLinux(const AValue: Boolean);
    procedure SetShowMobileDevices(const AValue: Boolean);
    procedure SetShowNetwork(const AValue: Boolean);
  public
    constructor Create(ATree: TShellTreeView); reintroduce;
  published
    /// <summary>Whether the desktop root shows the Linux (WSL) node. Default False.</summary>
    property ShowLinux: Boolean read GetShowLinux write SetShowLinux default False;
    /// <summary>Whether the desktop root shows mobile devices (virtual items such as mobile and portable). Default
/// False.</summary>
    property ShowMobileDevices: Boolean read GetShowMobileDevices write SetShowMobileDevices default False;
    /// <summary>Whether the desktop root shows the network node. Default False (avoids network browsing
/// delay).</summary>
    property ShowNetwork: Boolean read GetShowNetwork write SetShowNetwork default False;
  end;

  /// <summary>
  ///   Shell folder D2D tree. Extends TCustomTreeView with system icons and lazy folder expansion. Fires OnChange
  ///   when the selection changes, and if a ShellList (TShellListView) is connected, updates that list's RootFolder
  ///   to the selected path automatically.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TShellTreeView = class(TCustomTreeView)
  private
    FAllowShellMenu: Boolean;
    FIconCache: TShellIconCache;
    FLastDeviceGen: Cardinal;
    FRootFolder: string;
    FShellList: TShellListView;
    FShowLinux: Boolean;
    FShowMobileDevices: Boolean;
    FShowNetwork: Boolean;
    FVisibility: TShellVisibility;
    FAsyncLoad: Boolean;
    { Whether this control is still alive: read when the worker's result comes back. }
    FAlive: IAliveToken;
    FEnumerated: TDictionary<string, Boolean>;   // folders whose children have already been read (see DoNodeExpand)
    { Request serial number. Used to discard old results arriving late. }
    FLoadGen: Integer;
    FLoading: Boolean;
    { SelectPath request that came in during loading - retried after the root is filled. }
    FPendingSelect: string;

    FOnChange: TNotifyEvent;
    FOnLoaded: TNotifyEvent;

    function  AcceptDesktopNode(ANode: TShellNode): Boolean;
    procedure FillRootNodes(AKids: TObjectList<TShellNode>);
    function  GetSelectedPath: string;
    procedure SetRootFolder(const AValue: string);
    procedure SetShellList(AValue: TShellListView);
    procedure SetShowLinux(AValue: Boolean);
    procedure SetShowMobileDevices(AValue: Boolean);
    procedure SetShowNetwork(AValue: Boolean);
  protected
    function  GetNodeHasChildren(ANode: TTreeNode): Boolean; override;
    function  NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap; override;
    procedure DoNodeClick(ANode: TTreeNode); override;
    procedure DoNodeExpand(ANode: TTreeNode); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>
    ///   Handles right-click. If <c>AllowShellMenu</c> is on and the selected node is a real path, shows the Windows
    ///   default context menu.
    /// </summary>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Raises <see cref="OnLoaded"/> when loading the root finishes.</summary>
    procedure DoLoaded; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   File system paths of the checked nodes.
    /// </summary>
    /// <returns>Path array. Empty if none is checked.</returns>
    /// <remarks>
    ///   Warning: the contents of folders never expanded are not included. A shell tree reads children only
    ///   when expanded, so for a checked folder never expanded only the folder's own path comes out. To expand
    ///   inside and get files, the caller walks that path itself.
    /// </remarks>
    function  CheckedPaths: TArray<string>;
    /// <summary>File system path of the currently selected shell node (read-only). Empty if nothing is
/// selected.</summary>
    property SelectedPath: string read GetSelectedPath;
    /// <summary>
    ///   File system paths of the selected nodes. At most one element when <see cref="TCustomTreeView.MultiSelect"/>
    ///   is False (= <see cref="SelectedPath"/>).
    /// </summary>
    function  SelectedPaths: TArray<string>;
    /// <summary>Expands ancestors in turn so the folder is visible and selects that node.</summary>
    /// <param name="APath">File system path of the folder to select.</param>
    /// <returns>True if found and selected. False for a path not in the tree (network, hidden etc.).</returns>
    /// <remarks>
    ///   Warning: <see cref="SelectedPath"/> is read-only: there was no way to do "open with this folder
    ///   selected". A folder picker (<c>TShellTreeComboBox</c>) must have the current folder selected every
    ///   time it opens, so this method fills that role.
    ///   <para>Warning: it reads while expanding: a shell tree makes children only when expanded, so it must
    ///   fill one layer at a time from the top to find the next piece.</para>
    ///   <para>Warning: special nodes without a path (such as This PC) are seen as places to pass through:
    ///   expand one layer and search inside, because the drives are below them.</para>
    /// </remarks>
    function  SelectPath(const APath: string): Boolean;
    /// <summary>Whether the root is being read on a worker thread.</summary>
    property Loading: Boolean read FLoading;
    /// <summary>Occurs when loading the root is finished (both sync and async).</summary>
    /// <remarks>
    ///   Warning: if <see cref="AsyncLoad"/> is on, the tree is empty when the <see cref="RootFolder"/>
    ///   assignment returns. Count or select nodes in this event (<see cref="SelectPath"/> is an exception: while
    ///   loading it retries automatically when done).
    /// </remarks>
    property OnLoaded: TNotifyEvent read FOnLoaded write FOnLoaded;
  published
    /// <summary>
    ///   Whether right-click shows the Windows default context menu (default False).
    ///   Warning: the menu includes delete and rename. That is why the default is off.
    /// </summary>
    property AllowShellMenu: Boolean read FAllowShellMenu write FAllowShellMenu default False;
    /// <summary>Whether the root is read on a worker thread (default <c>True</c>).</summary>
    /// <remarks>
    ///   Warning: what is expensive is not our code but the per-item shell COM calls
    ///   (<c>IEnumIDList.Next</c>). It cannot be made faster, so moving it off the UI thread is the cure.
    ///   <para>Warning: expanding (<c>DoNodeExpand</c>) stays synchronous: <see cref="SelectPath"/> goes down
    ///   expanding one layer at a time, so making that asynchronous would leave the next layer unfindable.
    ///   Expanding is a user action and one folder's worth, so the pause is short.</para>
    /// </remarks>
    property AsyncLoad: Boolean read FAsyncLoad write FAsyncLoad default True;
    /// <summary>SVG image list whose icons are drawn by node ImageIndex.</summary>
    property Images;
    /// <summary>A tab stop by default, since nodes are moved with the keyboard.</summary>
    property TabStop default True;
    { Warning: what the ancestor (TCustomTreeView) declared protected is raised to published here:
      protected has no RTTI, so it cannot be touched in the designer, and writing it to .dfm makes form loading fail. }
    property MultiSelect;
    /// <summary>Root folder path shown in the tree. The desktop root (This PC, network etc.) if empty.</summary>
    property RootFolder: string read FRootFolder write SetRootFolder;
    property ShowCheckBoxes;
    /// <summary>Whether pressing anywhere on the row expands (default True). Off, it expands only at the
/// chevron.</summary>
    /// <remarks>Warning: turn it off where pressing is choosing: in a tree where selection is the decision,
    ///   like a folder picker, with it on even pressing the chevron is treated as selection and the folder is
    ///   picked before you can look inside.</remarks>
    property ToggleOnNodeClick;
    /// <summary>Group for showing the special nodes of the desktop root
/// (ShowLinux/ShowMobileDevices/ShowNetwork).</summary>
    property Visibility: TShellVisibility read FVisibility;
    /// <summary>
    ///   Connected shell list control (TShellListView). Clicking a folder node updates that control's RootFolder to
    ///   the selected path.
    ///   Set to nil automatically by FreeNotification when the ShellList is released.
    /// </summary>
    property ShellList: TShellListView read FShellList write SetShellList;
    /// <summary>Raised when the selected node changes.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnCheckClick;
    property OnSelectionChange;
  end;


{ ---- SCShellTreeComboBox ---- }


type
  /// <summary>A cell for picking one folder. The drop-down opens a shell folder tree.</summary>
  /// <remarks>
  ///   Warning: the cell is read-only: a path is picked, not typed. Accepting hand-typed paths would need
  ///   existence, permission and format checks, which is not this cell's job.
  ///   <para>Warning: setting <see cref="Path"/> in code does not fire <see cref="OnChange"/>: the event tells
  ///   only what the user picked (otherwise the side writing the value back would be re-entered by its own
  ///   event).</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TShellTreeComboBox = class(TDropdownEdit)
  private
    FPath: string;
    { Whether the tree root has been requested once already: it is filled only when first opened. }
    FRootRequested: Boolean;
    FTree: TShellTreeView;

    FOnChange: TNotifyEvent;
    procedure SetPath(const AValue: string);
    procedure TreeChanged(ASender: TObject);
    procedure TreeNodeDblClick(ANode: TTreeNode);
  protected
    /// <summary>Always False: the text is <c>Path</c>.</summary>
    /// <returns>False.</returns>
    function  IsTextStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Opens the drop-down: selects the current folder in the tree right before opening.</summary>
    /// <remarks>Warning: the <c>OnDropdown</c> event is not used: it is the consumer's place, and
    ///   intercepting it here would leave the user of this cell unable to use it at all.</remarks>
    procedure ShowDropdown; override;
    /// <summary>True: folders are found in the tree with the arrow keys and picked with Enter.</summary>
    function  KeysGoToDropdown: Boolean; override;
    /// <summary>The tree on the drop-down. Used for touching display options.</summary>
    property Tree: TShellTreeView read FTree;
  published
    /// <summary>Path of the picked folder. Setting it in code does not fire <see cref="OnChange"/>.</summary>
    property Path: string read FPath write SetPath;
    /// <summary>Read-only. Default True: the path is picked from the tree.</summary>
    property ReadOnly default True;
    /// <summary>Drop-down height. Default 320.</summary>
    property DropdownHeight default 320;
    /// <summary>When the user changed the folder.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;


implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Generics.Defaults,
  System.Log,
  System.Utils,
  System.ShellExecute,
  System.Lang,
  Vcl.Controls,
  System.StrUtils;
{$ENDREGION}

{ ---- SCShellCore ---- }


function ILClone(pidl: PItemIDList): PItemIDList; stdcall; external 'shell32.dll' name 'ILClone';
function ILCombine(pidl1, pidl2: PItemIDList): PItemIDList; stdcall; external 'shell32.dll' name 'ILCombine';
procedure ILFree(pidl: PItemIDList); stdcall; external 'shell32.dll' name 'ILFree';
function StrRetToBufW(pstr: Pointer; pidl: PItemIDList; pszBuf: PWideChar; cchBuf: UINT): HRESULT; stdcall;
  external 'shlwapi.dll' name 'StrRetToBufW';

constructor TShellFolder.Create(AParent: TShellFolder; ID: PItemIDList; SF: IShellFolder);
begin
  inherited Create;
  FParent := AParent;
  FShellFolder := SF;
  FPIDL := ILClone(ID);
  if Assigned(AParent) and Assigned(AParent.FFullPIDL) then
    FFullPIDL := ILCombine(AParent.FFullPIDL, ID)
  else
    FFullPIDL := ILClone(ID);
end;

destructor TShellFolder.Destroy;
begin
  if Assigned(FPIDL) then
    ILFree(FPIDL);
  if Assigned(FFullPIDL) then
    ILFree(FFullPIDL);
  inherited Destroy;
end;

function TShellFolder.GetParentShellFolder: IShellFolder;
begin
  if Assigned(FParent) and Assigned(FParent.FShellFolder) then
    Result := FParent.FShellFolder
  else if Assigned(FShellFolder) then
    Result := FShellFolder
  else
    SHGetDesktopFolder(Result);
end;

function NameOf(const AFolder: IShellFolder; APidl: PItemIDList; AFlags: DWORD): string;
var
  Ret: TStrRet;
  Buffer: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  if Assigned(AFolder) and Succeeded(AFolder.GetDisplayNameOf(APidl, AFlags, Ret)) and
     Succeeded(StrRetToBufW(@Ret, APidl, @Buffer[0], Length(Buffer))) then
    Result := PWideChar(@Buffer[0]);
end;

function TShellFolder.GetDisplayName: string;
begin
  Result := NameOf(GetParentShellFolder, FPIDL, SHGDN_INFOLDER);
end;

function TShellFolder.GetPathName: string;
begin
  Result := NameOf(GetParentShellFolder, FPIDL, SHGDN_FORPARSING);
end;

function TShellFolder.GetIsFolder: Boolean;
var
  Attributes: ULONG;
  Item: PItemIDList;
begin
  { a file the shell opens as a folder (.zip, .cab) is a file: it has a stream }
  Attributes := SFGAO_FOLDER or SFGAO_STREAM;
  Item := FPIDL;
  Result := Succeeded(GetParentShellFolder.GetAttributesOf(1, @Item, @Attributes)) and
    (Attributes and (SFGAO_FOLDER or SFGAO_STREAM) = SFGAO_FOLDER);
end;


{ ---- SCShellListView ---- }


function SystemImageList(ALarge: Boolean): HIMAGELIST;
var
  LInfo: TSHFileInfo;
begin
  var LFlags: UINT := SHGFI_SYSICONINDEX;

  if ALarge then
  begin
    LFlags := LFlags or SHGFI_LARGEICON;
  end
  else
  begin
    LFlags := LFlags or SHGFI_SMALLICON;
  end;

  Result := HIMAGELIST(SHGetFileInfo('C:\', 0, LInfo, SizeOf(LInfo), LFlags));
end;

var
  { by extension; "\": a folder }
  GIconIndices: TDictionary<string, Integer>;

function FileIconIndex(const AFileName: string; AFolder: Boolean): Integer;
var
  Info: TSHFileInfo;
begin
  var Extension := if AFolder then '\' else ExtractFileExt(AFileName).ToLower;
  if GIconIndices = nil then
    GIconIndices := TDictionary<string, Integer>.Create;
  if GIconIndices.TryGetValue(Extension, Result) then
    Exit;
  FillChar(Info, SizeOf(Info), 0);
  SHGetFileInfo(PChar(if AFolder then 'folder' else 'file' + Extension),
    if AFolder then FILE_ATTRIBUTE_DIRECTORY else FILE_ATTRIBUTE_NORMAL, Info, SizeOf(Info),
    SHGFI_SYSICONINDEX or SHGFI_USEFILEATTRIBUTES);
  Result := Info.iIcon;
  GIconIndices.Add(Extension, Result);
end;

function DiskIconIndex(const AFileName: string): Integer;
var
  Info: TSHFileInfo;
begin
  FillChar(Info, SizeOf(Info), 0);
  Result := if SHGetFileInfo(PChar(AFileName), 0, Info, SizeOf(Info), SHGFI_SYSICONINDEX) <> 0 then Info.iIcon
    else FileIconIndex(AFileName, False);
end;

const
  IID_IImageList: TGUID = '{46EB5926-582E-4017-9FDF-E8998DAA0950}';

// 요청 픽셀 크기에 맞는 시스템 이미지 리스트(SMALL/LARGE/EXTRALARGE/JUMBO)에서
// 아이콘 핸들을 추출한다. 고DPI(150/200%)에서 16/32 고정 아이콘 업스케일로 흐려지는
// 문제를 방지 — 타깃보다 같거나 큰 원본 리스트를 골라 다운스케일(선명)하게 한다.
// 반환 HICON 은 호출자가 DestroyIcon 으로 해제. 실패 시 0.
function SizedSystemIcon(ASizePx, AIndex: Integer): HICON;
var
  LShil: Integer;
  LListPtr: Pointer;
begin
  Result := 0;

  if ASizePx <= 16 then
  begin
    LShil := SHIL_SMALL;
  end
  else
  if ASizePx <= 32 then
  begin
    LShil := SHIL_LARGE;
  end
  else
  if ASizePx <= 48 then
  begin
    LShil := SHIL_EXTRALARGE;
  end
  else
  begin
    LShil := SHIL_JUMBO;
  end;

  // SHGetImageList 의 out 은 Pointer 형 — 원시 포인터로 받고 사용 후 _Release.
  // IImageList 인터페이스 포인터는 HIMAGELIST 와 호환되어 ImageList_GetIcon 에 그대로 전달.
  LListPtr := nil;
  if Succeeded(SHGetImageList(LShil, IID_IImageList, LListPtr)) and (LListPtr <> nil) then
  begin
    try
      Result := ImageList_GetIcon(HIMAGELIST(LListPtr), AIndex, ILD_TRANSPARENT);
    finally
      IUnknown(LListPtr)._Release;   // SHGetImageList 가 부여한 참조 해제
    end;
  end;
end;

{$REGION 'TShellIconCache'}
constructor TShellIconCache.Create;
begin
  inherited Create;
  FCache := TDictionary<Int64, ID2D1Bitmap>.Create;
end;

destructor TShellIconCache.Destroy;
begin
  FreeAndNil(FCache);
  inherited Destroy;
end;

function TShellIconCache.IconBitmap(ASysIconIndex, ASizePx: Integer; AD2D: TD2DCanvas): ID2D1Bitmap;
begin
  var LKey := (Int64(ASysIconIndex) shl 16) or ASizePx;

  if FCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LIcon := SizedSystemIcon(ASizePx, ASysIconIndex);

  if LIcon <> 0 then
  begin
    try
      Result := AD2D.CreateBitmapFromHIcon(LIcon);
    finally
      DestroyIcon(LIcon);
    end;
  end;

  FCache.Add(LKey, Result);
end;

procedure TShellIconCache.Invalidate;
begin
  FCache.Clear;
end;
{$ENDREGION}

{$REGION 'TShellNode'}
destructor TShellNode.Destroy;
begin
  if FAbsoluteID <> nil then
  begin
    CoTaskMemFree(FAbsoluteID);
    FAbsoluteID := nil;
  end;

  inherited Destroy;
end;

function TShellNode.GetSysIconIndex: Integer;
begin
  if FSysIconResolved then
  begin
    Result := FSysIconIndex;
    Exit;
  end;

  { 실패해도 다시 묻지 않는다 — 못 얻는 항목을 그릴 때마다 셸을 두드리면
    스크롤이 그만큼 느려진다. }
  FSysIconResolved := True;
  FSysIconIndex := 0;

  var LSfi: TSHFileInfo;
  FillChar(LSfi, SizeOf(LSfi), 0);

  // 가상 항목(::{GUID})은 경로가 없으므로 PIDL 로 묻는다.
  // (중괄호 주석 안에 '}' 가 있으면 거기서 주석이 닫힌다 — 그래서 // 로 쓴다.)
  if (FPathName = '') or FPathName.StartsWith('::') then
  begin
    if FAbsoluteID <> nil then
    begin
      if SHGetFileInfo(PChar(FAbsoluteID), 0, LSfi, SizeOf(LSfi),
           SHGFI_PIDL or SHGFI_SYSICONINDEX or SHGFI_SMALLICON) <> 0 then
      begin
        FSysIconIndex := LSfi.iIcon;
      end;
    end;
  end
  else
  begin
    if SHGetFileInfo(PChar(FPathName), 0, LSfi, SizeOf(LSfi),
         SHGFI_SYSICONINDEX or SHGFI_SMALLICON) <> 0 then
    begin
      FSysIconIndex := LSfi.iIcon;
    end;
  end;

  Result := FSysIconIndex;
end;
{$ENDREGION}

// 파일 크기 · 수정 시각 · 형식 이름을 채운다. 접근 실패는 의도적으로 무시한다.
// 확장자 → 셸 형식 이름 캐시.
// 주의: 한 폴더에 같은 확장자가 수백 개씩 있는 것이 보통이라, 확장자 단위로 한 번만
//   물으면 호출 수가 항목 수에서 확장자 종수로 줄어든다(System32: 4984 -> 수십).
var
  GTypeNameCache: TDictionary<string, string> = nil;
  { 주의: 폴더 열거는 풀 스레드에서 돈다 — 큰 폴더를 읽는 중에 폴더를 또 바꾸면 워커 둘이 동시에 이 캐시를 쓰고,
    트리의 동기 열거(메인)와도 겹친다. 잠그지 않으면 재해시 도중의 접근으로 사전이 깨진다. }
  GTypeNameLock: TObject = nil;

/// <summary>확장자로 셸 형식 이름을 얻는다(캐시).</summary>
/// <remarks>
///   주의: <c>SHGFI_USEFILEATTRIBUTES</c> 를 준다 — 실제 파일을 건드리지 말고 <b>확장자만</b>
///   보고 판단하라는 뜻이다. 이것이 없으면 셸이 파일마다 디스크를 열어 확인한다
///   (System32 4984개 기준 2087ms -> 71ms).
/// </remarks>
function ShellTypeNameOf(const AFileName: string): string;
begin
  var LExt := LowerCase(TPath.GetExtension(AFileName));

  { 확장자가 없는 파일은 이름 자체가 형식을 좌우할 수 있어 캐시하지 않는다. }
  if LExt <> '' then
  begin
    TMonitor.Enter(GTypeNameLock);
    try
      if GTypeNameCache.TryGetValue(LExt, Result) then
      begin
        Exit;
      end;
    finally
      TMonitor.Exit(GTypeNameLock);
    end;
  end;

  Result := '';

  var LSfi: TSHFileInfo;
  FillChar(LSfi, SizeOf(LSfi), 0);   // 미초기화 시 실패하면 szTypeName 이 스택 가비지
  if SHGetFileInfo(PChar(AFileName), FILE_ATTRIBUTE_NORMAL, LSfi, SizeOf(LSfi),
       SHGFI_TYPENAME or SHGFI_USEFILEATTRIBUTES) <> 0 then
  begin
    Result := PChar(@LSfi.szTypeName);
  end;

  // 셸에 묻는 동안은 잠그지 않는다 — 같은 확장자를 두 스레드가 함께 물어도 답이 같다.
  if LExt <> '' then
  begin
    TMonitor.Enter(GTypeNameLock);
    try
      GTypeNameCache.AddOrSetValue(LExt, Result);
    finally
      TMonitor.Exit(GTypeNameLock);
    end;
  end;
end;

procedure FillFileInfo(const ANode: TShellNode);
begin
  ANode.FSize := -1;

  if ANode.FIsFolder then
  begin
    Exit;
  end;

  if ANode.FPathName = '' then
  begin
    Exit;
  end;

  { 크기·수정 시각을 한 번의 호출로 얻는다.
    주의: TFile.GetSize 와 GetLastWriteTime 은 각각 따로 파일을 조회한다 — 같은 정보를
      두 번 묻는 셈이라 GetFileAttributesEx 한 번으로 합친다(612ms -> 136ms). }
  var LAttr: TWin32FileAttributeData;
  if GetFileAttributesEx(PChar(ANode.FPathName), GetFileExInfoStandard, @LAttr) then
  begin
    ANode.FSize := (Int64(LAttr.nFileSizeHigh) shl 32) or LAttr.nFileSizeLow;

    var LLocal: TSystemTime;
    var LFt: TFileTime;
    if FileTimeToLocalFileTime(LAttr.ftLastWriteTime, LFt) and
       FileTimeToSystemTime(LFt, LLocal) then
    begin
      { 날짜가 유효 범위를 벗어나면(손상된 타임스탬프) 0 으로 둔다. }
      try
        ANode.FModified := SystemTimeToDateTime(LLocal);
      except
        on E: EConvertError do
        begin
          ANode.FModified := 0;
        end;
      end;
    end;
  end;

  // 파일 형식 이름
  try
    ANode.FTypeName := ShellTypeNameOf(ANode.FPathName);
  except
    on E: Exception do
    begin
      // 셸 형식 조회 실패 — 의도적 무시
    end;
  end;
end;

// 부모 SF 기준 자식의 '원시 파싱 이름'(SHGDN_FORPARSING)을 반환한다.
// 파일시스템 항목은 전체 경로("C:\..."), 가상 항목은 "::{GUID}" 형태.
// 주의: TShellFolder.PathName 은 RTL 이 "::{...}" 를 표시 이름으로 되돌리므로
// 분류·내비게이션에 쓸 수 없다 → GetDisplayNameOf 를 직접 호출해 원시값을 얻는다.
function ParseNameOf(const ASF: IShellFolder; APidl: PItemIDList): string;
var
  LSr: TStrRet;
begin
  Result := '';
  FillChar(LSr, SizeOf(LSr), 0);

  if ASF.GetDisplayNameOf(APidl, SHGDN_FORPARSING, LSr) <> S_OK then
  begin
    Exit;
  end;

  case LSr.uType of
    STRRET_WSTR:
    begin
      Result := LSr.pOleStr;
      CoTaskMemFree(LSr.pOleStr);
    end;

    STRRET_OFFSET:
    begin
      Result := string(PAnsiChar(PByte(APidl) + LSr.uOffset));
    end;

    STRRET_CSTR:
    begin
      Result := string(PAnsiChar(@LSr.cStr[0]));
    end;
  end;
end;

// 가상 항목의 파싱 이름("::{GUID}...")을 보고 특수 분류를 판정한다.
function ClassifyShellKind(const APathName: string): TShellItemKind;
begin
  Result := sikNormal;

  // 파일시스템 경로("C:\", "::{" 로 시작하지 않음)는 일반 항목
  if (APathName = '') or (Pos('::{', APathName) <> 1) then
  begin
    Exit;
  end;

  var LP := UpperCase(APathName);

  if Pos('20D04FE0-3AEA-1069', LP) > 0 then
  begin
    Result := sikThisPC;
  end
  else
  if (Pos('F02C1A0D-BE21-4350', LP) > 0) or (Pos('208D2C60-3AEA-1069', LP) > 0) then
  begin
    Result := sikNetwork;
  end
  else
  if Pos('B2B4A4D1-2754-4140', LP) > 0 then
  begin
    Result := sikLinux;
  end
  else
  if Pos('645FF040-5081-101B', LP) > 0 then
  begin
    Result := sikRecycleBin;
  end
  else
  if (Pos('26EE0668-A00A-44D7', LP) > 0) or (Pos('21EC2020-3AEA-1069', LP) > 0) then
  begin
    Result := sikControlPanel;
  end
  else
  if (Pos('679F85CB-0220-4080', LP) > 0)   // 즐겨찾기(Quick access)
  or (Pos('F874310E-B6B7-47DC', LP) > 0)   // 홈(Home)
  or (Pos('E88865EA-0E1C-4E20', LP) > 0)   // 갤러리(Gallery)
  or (Pos('031E4825-7B94-4DC3', LP) > 0)   // 라이브러리(Libraries)
  or (Pos('5399E694-6CE5-4D6C', LP) > 0)   // 동영상 등 가상 라이브러리 중복
  or (Pos('2CC5CA98', LP) > 0) then        // "이 컴퓨터 정보" 도움말 링크
  begin
    Result := sikQuickAccess;   // Windows11 셸 의사-루트 — 항상 숨김
  end
  else
  begin
    Result := sikOther;
  end;
end;

// APath 경로('' 이면 바탕화면 루트 — 탐색기처럼 내 PC/네트워크/Linux 등이 최상위)를
// 나타내는 TShellFolder 를 생성한다. 반환값이 nil 이 아니면 호출자가 Free 해야 한다.
function PathToShellFolder(const APath: string): TShellFolder;
var
  LDesktop: IShellFolder;
  LPidl: PItemIDList;
  LEaten: ULONG;
  LAttr: ULONG;
begin
  Result := nil;

  if SHGetDesktopFolder(LDesktop) <> S_OK then
  begin
    Exit;
  end;

  if APath = '' then
  begin
    // 바탕화면 루트 PIDL 획득(탐색기 트리 최상위 = 바탕화면 네임스페이스)
    if SHGetSpecialFolderLocation(0, CSIDL_DESKTOP, LPidl) = S_OK then
    begin
      try
        Result := TShellFolder.Create(nil, LPidl, LDesktop);
      finally
        CoTaskMemFree(LPidl);
      end;
    end;

    Exit;
  end;

  LAttr := 0;

  if LDesktop.ParseDisplayName(0, nil, PWideChar(APath), @LEaten, @LPidl, @LAttr) <> S_OK then
  begin
    Exit;
  end;

  try
    Result := TShellFolder.Create(nil, LPidl, LDesktop);
  finally
    CoTaskMemFree(LPidl);
  end;
end;

function EnumShellChildren(const APath: string; AIncludeFiles: Boolean): TObjectList<TShellNode>;
var
  LFolder: TShellFolder;
  LHolder: TShellFolder;
  LFolderSF: IShellFolder;
  LSortDesktop: IShellFolder;
  LSortSF: IShellFolder;   { 비교자가 캡처한다 — 인라인 변수는 캡처 불가 }
  LEnum: IEnumIDList;
  LChildPidl: PItemIDList;
  LFetched: ULONG;
  LFlags: DWORD;
begin
  Result := TObjectList<TShellNode>.Create(True);
  LFolder := PathToShellFolder(APath);

  if LFolder = nil then
  begin
    Exit;
  end;

  LHolder := nil;
  try
    // 이 폴더 '자신' 의 IShellFolder 를 확보한다.
    // 주의: TShellFolder.ShellFolder 는 '부모' SF 라서 그대로 EnumObjects 하면
    // 부모의 자식(예: Desktop 내용)이 열거된다 → 반드시 이 폴더의 절대 PIDL 로
    // BindToObject 하여 폴더 자신의 SF 를 얻는다("내 PC"·드라이브·일반 폴더 공통).
    // 바탕화면 루트('')는 자기 자신 BindToObject 가 불가하므로 Desktop SF 를 직접 사용.
    LFolderSF := nil;

    if APath = '' then
    begin
      SHGetDesktopFolder(LFolderSF);
    end
    else
    begin
      LFolder.ShellFolder.BindToObject(LFolder.AbsoluteID, nil, IID_IShellFolder, Pointer(LFolderSF));
    end;

    if LFolderSF = nil then
    begin
      Exit;
    end;

    // 자식의 DisplayName/IsFolder 는 RTL 에서 child.ParentShellFolder
    // (= 부모 TShellFolder 의 .ShellFolder)로 해석된다. PathToShellFolder 가 만든
    // LFolder 의 .ShellFolder 는 Desktop 이라 드라이브 등 '가상 항목'의 이름이 빈다.
    // → .ShellFolder 가 LFolderSF 인 홀더를 만들어 자식의 부모로 사용한다.
    LHolder := TShellFolder.Create(nil, LFolder.AbsoluteID, LFolderSF);

    LFlags := SHCONTF_FOLDERS;

    if AIncludeFiles then
    begin
      LFlags := LFlags or SHCONTF_NONFOLDERS;
    end;

    if LFolderSF.EnumObjects(0, LFlags, LEnum) <> S_OK then
    begin
      Exit;
    end;

    // IEnumIDList.Next 가 반환하는 child PIDL 은
    // TShellFolder.Create 내부에서 CopyPIDL 로 복사된다.
    // 자식 TShellFolder 는 '이 폴더의 SF(LFolderSF)' 를 부모로 생성해야
    // DisplayName/PathName/Icon 이 올바르게 해석된다.
    // AbsoluteID(FFullPIDL) 는 TShellFolder 가 소유하므로
    // ILClone 으로 별도 복제본을 노드에 보유한다.
    while LEnum.Next(1, LChildPidl, LFetched) = S_OK do
    begin
      try
        var LChild := TShellFolder.Create(LHolder, LChildPidl, LFolderSF);
        try
          { 폴더만 달라고 해도 셸은 ZIP 을 함께 준다 — 파일이므로 폴더 트리에는 내지 않는다 }
          if not AIncludeFiles and not LChild.IsFolder then
          begin
            Continue;
          end;

          var LNode := TShellNode.Create;
          try
            LNode.FDisplayName  := LChild.DisplayName;
            LNode.FIsFolder     := LChild.IsFolder;
            // 원시 파싱 이름(전체 경로 또는 "::{GUID}") — 분류·내비게이션에 사용
            LNode.FPathName     := ParseNameOf(LFolderSF, LChildPidl);
            { 주의: 아이콘 인덱스는 여기서 묻지 않는다 — SysIconIndex 를 처음 읽을 때
              (즉 화면에 그릴 때) 해석한다. 열거 시점 조회는 System32 에서만 1.2초였다. }
            LNode.FAbsoluteID   := ILClone(LChild.AbsoluteID);
            LNode.FSpecialKind  := ClassifyShellKind(LNode.FPathName);
            FillFileInfo(LNode);
            Result.Add(LNode);   // 성공 시 소유권 리스트로 이전
          except
            LNode.Free;
            raise;
          end;
        finally
          LChild.Free;
        end;
      finally
        { TShellFolder.Create 가 예외를 던져도 IEnumIDList.Next 가 할당한 PIDL 을 반드시 해제한다. }
        CoTaskMemFree(LChildPidl);
        LChildPidl := nil;
      end;
    end;
  finally
    LHolder.Free;   // nil-safe
    LFolder.Free;
  end;

  // 정렬: 폴더 우선 → 셸 네이티브 순서(IShellFolder.CompareIDs) — 탐색기와 동일.
  // CompareIDs 는 드라이브를 문자순(C:→D:→E:)으로, 특수 폴더를 셸 표준 순서로 정렬한다.
  // (단순 DisplayName 알파벳 정렬은 한글 드라이브명 등에서 탐색기와 순서가 어긋난다.)
  //
  // 주의: 비교는 '이 폴더 자신의 SF' 에 '자식(상대) PIDL' 로 묻는다.
  //   CompareIDs 는 원래 자기 폴더 기준 상대 PIDL 을 받는 API 다. 데스크톱 SF 에
  //   절대 PIDL 을 주면 비교 한 번마다 루트부터 폴더 사슬을 다시 풀어 내려간다 —
  //   C:\Windows\System32(5184개) 정렬이 55초에서 61ms 로, 900배 차이가 났다.
  //   ILFindLastID 는 절대 PIDL 안의 마지막 SHITEMID 를 가리키므로 별도 할당이 없다.
  if LFolderSF <> nil then
  begin
    LSortSF := LFolderSF;
  end
  else
  begin
    SHGetDesktopFolder(LSortDesktop);
    LSortSF := LSortDesktop;
  end;

  Result.Sort(TComparer<TShellNode>.Construct(
    function(const A, B: TShellNode): Integer
    begin
      if A.IsFolder <> B.IsFolder then
      begin
        Result := Ord(B.IsFolder) - Ord(A.IsFolder);
        Exit;
      end;

      if (LSortSF <> nil) and (A.AbsoluteID <> nil) and (B.AbsoluteID <> nil) then
      begin
        // CompareIDs 는 HRESULT 의 하위 16비트(부호 있는 SHORT)에 비교 결과를 담는다.
        Result := SmallInt(LSortSF.CompareIDs(0,
          ILFindLastID(A.AbsoluteID), ILFindLastID(B.AbsoluteID)));
      end
      else
      begin
        Result := AnsiCompareText(A.DisplayName, B.DisplayName);
      end;
    end));
end;

procedure EnumShellChildrenAsync(const APath: string; AIncludeFiles: Boolean;
  const AAlive: IAliveToken; const AOnDone: TShellEnumDoneProc);
var
  { 워커·메인 양쪽 클로저가 캡처한다 — 인라인 변수는 캡처할 수 없다. }
  LPath: string;
  LIncludeFiles: Boolean;
  LAlive: IAliveToken;
  LDone: TShellEnumDoneProc;
begin
  if not Assigned(AOnDone) then
  begin
    Exit;
  end;

  LPath := APath;
  LIncludeFiles := AIncludeFiles;
  LAlive := AAlive;
  LDone := AOnDone;

  TAsync.Run(
    procedure
    var
      LItems: TObjectList<TShellNode>;
    begin
      { 주의: 워커 스레드도 <b>제 아파트를 열어야</b> 셸 COM 을 쓸 수 있다 — 안 열면
        SHGetDesktopFolder 부터 CO_E_NOTINITIALIZED 로 실패해 목록이 통째로 빈다.
        주의: 파일시스템 셸 폴더는 인프로세스라 STA 로 열어도 메시지 펌프가 필요 없다. }
      var LCo := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
      try
        try
          LItems := EnumShellChildren(LPath, LIncludeFiles);
        except
          on E: Exception do
          begin
            { 주의: 실패해도 <b>빈 목록으로 완료를 알린다</b> — 알리지 않으면 요청한 컨트롤이
              「적재 중」에 붙박여 다음 요청까지 함께 막힌다. }
            TLog.Instance.Error(SRes(@SShellCoreEnumFailedFormat, [LPath, E.ClassName, E.Message]), 'Shell');
            LItems := TObjectList<TShellNode>.Create(True);
          end;
        end;
      finally
        { 주의: 성공한 초기화만 되돌린다 — S_FALSE(이미 열려 있음)도 짝을 맞춰야 하고,
          RPC_E_CHANGED_MODE 로 실패했으면 남의 아파트를 닫아서는 안 된다. }
        if Succeeded(LCo) then
        begin
          CoUninitialize;
        end;
      end;

      TAsync.Post(
        procedure
        begin
          { 주의: 표식이 내려갔으면(요청한 컨트롤이 죽었으면) <b>여기서 버린다</b> —
            PostAlive 로 미루면 프로시저가 조용히 지워져 리스트를 해제할 사람이 없어진다. }
          if Assigned(LAlive) and not LAlive.Alive then
          begin
            LItems.Free;

            Exit;
          end;

          try
            LDone(LItems);
          finally
            LItems.Free;
          end;
        end);
    end);
end;

function ShellParentOf(const APath: string): string;
var
  LDesktop: IShellFolder;
  LPidl: PItemIDList;
  LEaten: ULONG;
  LAttr: ULONG;
begin
  Result := '';

  if APath = '' then
  begin
    Exit;   { 바탕화면 루트 — 더 올라갈 곳이 없다 }
  end;

  if SHGetDesktopFolder(LDesktop) <> S_OK then
  begin
    Exit;
  end;

  LPidl := nil;
  LEaten := 0;
  LAttr := 0;

  if LDesktop.ParseDisplayName(0, nil, PChar(APath), @LEaten, @LPidl, @LAttr) <> S_OK then
  begin
    Exit;
  end;

  try
    { 주의: 마지막 SHITEMID <b>하나</b>만 뗀다 — 이것이 「한 단계 위」의 정의다. }
    if not ILRemoveLastID(LPidl) then
    begin
      Exit;   { 이미 바탕화면 자신 }
    end;

    { 떼고 나서 비었으면 부모가 바탕화면이다 — 빈 문자열이 그 뜻이다. }
    if ILIsEmpty(LPidl) then
    begin
      Exit;
    end;

    Result := ParseNameOf(LDesktop, LPidl);
  finally
    CoTaskMemFree(LPidl);
  end;
end;

function ShellExecuteItem(const APath: string): Boolean;
begin
  // 빈 대상·가상 폴더 방어와 「32 이하는 오류」 판정은 전부 ShellOpen 안에 있다.
  Result := System.ShellExecute.ShellOpen(APath);
end;

function ShowShellContextMenu(AOwner: HWND; const APath: string; AX, AY: Integer): Boolean;
var
  LDesktop: IShellFolder;
  LParent: IShellFolder;
  LPidl: PItemIDList;
  LChild: PItemIDList;
  LMenu: IContextMenu;
  LEaten: LongWord;
  LAttrs: LongWord;
  LCmdInfo: TCMInvokeCommandInfo;
begin
  Result := False;
  if (AOwner = 0) or (APath = '') or APath.StartsWith('::') then
  begin
    Exit;
  end;

  if Failed(SHGetDesktopFolder(LDesktop)) then
  begin
    Exit;
  end;

  LEaten := 0;
  LAttrs := 0;
  if Failed(LDesktop.ParseDisplayName(AOwner, nil, PWideChar(APath), @LEaten, @LPidl, @LAttrs)) then
  begin
    Exit;
  end;

  try
    { IContextMenu 는 <b>부모 폴더</b>에서 자식 PIDL 로 얻는다 — 절대 PIDL 을 그대로
      GetUIObjectOf 에 넘기면 실패한다. }
    if Failed(SHBindToParent(LPidl, IShellFolder, Pointer(LParent), @LChild)) then
    begin
      Exit;
    end;

    if Failed(LParent.GetUIObjectOf(AOwner, 1, @LChild, IContextMenu, nil, Pointer(LMenu))) then
    begin
      Exit;
    end;

    var LPopup := CreatePopupMenu;
    if LPopup = 0 then
    begin
      Exit;
    end;

    try
      if Failed(LMenu.QueryContextMenu(LPopup, 0, 1, $7FFF, CMF_NORMAL)) then
      begin
        Exit;
      end;

      Result := True;

      { 주의: TPM_RETURNCMD 로 <b>선택만 받아온다</b>. 셸이 직접 실행하게 두면 어느 명령이
        돌았는지 알 수 없다. }
      var LCmd := Integer(TrackPopupMenu(LPopup,
        TPM_LEFTALIGN or TPM_RETURNCMD or TPM_RIGHTBUTTON, AX, AY, 0, AOwner, nil));

      if LCmd <= 0 then
      begin
        Exit;
      end;

      FillChar(LCmdInfo, SizeOf(LCmdInfo), 0);
      LCmdInfo.cbSize := SizeOf(LCmdInfo);
      LCmdInfo.hwnd := AOwner;
      LCmdInfo.lpVerb := MakeIntResourceA(LCmd - 1);   // QueryContextMenu 의 시작 ID 가 1
      LCmdInfo.nShow := SW_SHOWNORMAL;

      LMenu.InvokeCommand(LCmdInfo);
    finally
      DestroyMenu(LPopup);
    end;
  finally
    CoTaskMemFree(LPidl);
  end;
end;


{ ---- SCShellTreeView ---- }


{ 사람 친화적 파일 크기 문자열 반환. 폴더(ASize < 0)면 빈 문자열. }
function FormatShellSize(ASize: Int64): string;
const
  ONE_KB = Int64(1024);
  ONE_MB = Int64(1024) * 1024;
  ONE_GB = Int64(1024) * 1024 * 1024;
begin
  if ASize < 0 then
  begin
    Result := '';
    Exit;
  end;

  if ASize < ONE_KB then
  begin
    Result := Format('%d B', [ASize]);
  end
  else
  if ASize < ONE_MB then
  begin
    Result := Format('%.1f KB', [ASize / ONE_KB]);
  end
  else
  if ASize < ONE_GB then
  begin
    Result := Format('%.1f MB', [ASize / ONE_MB]);
  end
  else
  begin
    Result := Format('%.1f GB', [ASize / ONE_GB]);
  end;
end;

{$REGION 'TShellListView'}

constructor TShellListView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FShowFiles := True;
  FShowFolders := True;
  FShowParentItem := False;
  FParentIconIndex := -1;
  FAsyncLoad := True;
  FAlive := TAsync.NewAliveToken;
  FIconCache := TShellIconCache.Create;

  { 컬럼 4개 추가 — 96DPI 기준 논리 픽셀, 렌더 시 MulDiv 로 DPI 스케일 }
  var LCol := Columns.Add;
  LCol.Caption := SLang('shelllistview.col.name');
  LCol.Width   := 200;

  LCol := Columns.Add;
  LCol.Caption   := SLang('shelllistview.col.size');
  LCol.Width     := 80;
  LCol.Alignment := taRightJustify;   // 파일 크기는 우측정렬(탐색기식)

  LCol := Columns.Add;
  LCol.Caption := SLang('shelllistview.col.type');
  LCol.Width   := 120;

  LCol := Columns.Add;
  LCol.Caption := SLang('shelllistview.col.modified');
  LCol.Width   := 130;
end;

function TShellListView.IsColumnsStored: Boolean;
const
  CKeys: array[0..3] of string = ('shelllistview.col.name', 'shelllistview.col.size', 'shelllistview.col.type',
    'shelllistview.col.modified');
  CWidths: array[0..3] of Integer = (200, 80, 120, 130);
begin
  var LDefault := Columns.Count = Length(CKeys);
  for var I := 0 to Columns.Count - 1 do
  begin
    if not LDefault then
    begin
      Break;
    end;

    var LCol := Columns[I];
    var LAlign := taLeftJustify;
    if I = 1 then
    begin
      LAlign := taRightJustify;
    end;

    LDefault := (LCol.Caption = SLang(CKeys[I])) and (LCol.Width = CWidths[I]) and (LCol.Alignment = LAlign);
  end;

  Result := StoredUnlessDefault(Self, LDefault);
end;

destructor TShellListView.Destroy;
begin
  { 주의: 표식을 먼저 내린다 — 아직 돌고 있는 워커의 결과가 이 뒤에 도착해도 아무것도 만지지
    않는다. 토큰은 참조 카운트로 살아 있으므로 그 콜백이 안전하게 읽고 물러난다. }
  FAlive.Alive := False;
  FreeAndNil(FIconCache);
  inherited Destroy;

  // 아이템이 가리키던 노드는 아이템이 다 사라진 뒤에 내린다.
  FreeAndNil(FAllNodes);
end;

function TShellListView.MatchesMask(const AName: string): Boolean;
begin
  if FFileMask = '' then
  begin
    Exit(True);
  end;

  for var LPart in FFileMask.Split([';']) do
  begin
    var LPat := LPart.Trim;
    if LPat = '' then
    begin
      Continue;
    end;

    { '*.*' 는 '모두'를 뜻한다 — MatchesMask 규칙으로는 점 없는 이름이 빠진다. }
    if (LPat = '*') or (LPat = '*.*') then
    begin
      Exit(True);
    end;

    if TPath.MatchesPattern(AName, LPat, False) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TShellListView.ReloadItems;
var
  { 완료 콜백이 캡처한다 — 인라인 변수는 캡처할 수 없다. }
  LGen: Integer;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: 목록은 <b>지금</b> 비운다 — 비동기로 읽는 동안 옛 폴더의 내용을 남겨 두면, 이미 딴
    폴더로 옮겨 간 사용자가 그것을 지금 폴더의 내용으로 읽는다. }
  ClearItems;
  FNodesValid := False;
  if FAllNodes <> nil then
  begin
    FAllNodes.Clear;
  end;

  Inc(FLoadGen);
  LGen := FLoadGen;

  if not FAsyncLoad then
  begin
    FLoading := False;

    var LKids := EnumShellChildren(FRootFolder, FShowFiles);
    try
      FillItems(LKids);
    finally
      LKids.Free;
    end;

    DoLoaded;

    Exit;
  end;

  FLoading := True;
  EnumShellChildrenAsync(FRootFolder, FShowFiles, FAlive,
    procedure(AItems: TObjectList<TShellNode>)
    begin
      { 주의: 그 사이 더 새 요청이 있었다 — 늦게 온 옛 결과로 덮으면 화면이 뒤로 간다. }
      if LGen <> FLoadGen then
      begin
        Exit;
      end;

      FLoading := False;
      FillItems(AItems);
      DoLoaded;
    end);
end;

procedure TShellListView.DoLoaded;
begin
  if Assigned(FOnLoaded) then
  begin
    FOnLoaded(Self);
  end;
end;

procedure TShellListView.FillItems(AKids: TObjectList<TShellNode>);
begin
  { 노드를 전부 넘겨받아 든다 — 걸러 낸 것도 버리지 않는다(필터가 바뀌면 다시 쓴다). }
  if FAllNodes = nil then
  begin
    FAllNodes := TObjectList<TShellNode>.Create(True);
  end;

  AKids.OwnsObjects := False;
  for var LNode in AKids do
  begin
    FAllNodes.Add(LNode);
  end;

  AKids.Clear;

  FNodesFolder := FRootFolder;
  FNodesShowFiles := FShowFiles;
  FNodesValid := True;

  BuildItemsFromNodes;
end;

procedure TShellListView.RefilterItems;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: 필터(형식·이름·폴더 표시)는 열거 결과를 거르는 것뿐이다 — 디스크를 다시 읽을 까닭이 없다. 검색 칸에
    한 글자 칠 때마다 다시 열거하면 네트워크 폴더에서는 글자마다 멈춘다. }
  if FLoading then
  begin
    Exit;   // 읽는 중이다 — 도착하면 지금의 필터로 거른다.
  end;

  if not FNodesValid or (FNodesFolder <> FRootFolder) or (FNodesShowFiles <> FShowFiles) then
  begin
    ReloadItems;

    Exit;
  end;

  ClearItems;
  BuildItemsFromNodes;
  DoLoaded;
end;

procedure TShellListView.BuildItemsFromNodes;
begin
  BeginUpdate;   { 대량 추가 — 레이아웃 1회만(O(N²) 방지) }
  try
    { 주의: <c>..</c> 는 <b>맨 앞</b>이다 — 탐색기·명령 프롬프트가 그 자리에 두고, 정렬해도
      맨 위에 남는다. 올라갈 곳이 없으면 내지 않는다(ShowParentItem 의 설명 참조). }
    FHasParentRow := FShowParentItem and HasParentFolder;

    if FHasParentRow then
    begin
      var LUp := AddItem('..');
      LUp.SubItems.Add('');
      LUp.SubItems.Add('');
      LUp.SubItems.Add('');
    end;

    for var LSn in FAllNodes do
    begin
      { 형식 필터는 파일에만 — 폴더를 거르면 탐색 자체가 막힌다.
        이름 검색은 폴더에도 적용한다(탐색기의 검색과 같은 감각). }
      var LDrop := not LSn.IsFolder and not MatchesMask(LSn.DisplayName);

      { 주의: 폴더를 내지 않기로 했으면 여기서 뗀다 — 열거 쪽에는 「파일만」을 부탁할 인자가 없다. }
      if LSn.IsFolder and not FShowFolders then
      begin
        LDrop := True;
      end;

      if not LDrop and (FNameFilter <> '') then
      begin
        LDrop := not ContainsText(LSn.DisplayName, FNameFilter);
      end;

      if LDrop then
      begin
        Continue;
      end;

      var LIt := AddItem(LSn.DisplayName);
      LIt.Data     := LSn;
      LIt.OwnsData := False;   // 노드의 주인은 FAllNodes 다

      { 크기: 폴더는 빈 문자열, 파일은 사람친화 크기 }
      if LSn.IsFolder then
      begin
        LIt.SubItems.Add('');
      end
      else
      begin
        LIt.SubItems.Add(FormatShellSize(LSn.Size));
      end;

      LIt.SubItems.Add(LSn.TypeName);

      { 수정일: 0 이면 빈 문자열 }
      if LSn.Modified = 0 then
      begin
        LIt.SubItems.Add('');
      end
      else
      begin
        LIt.SubItems.Add(FormatDateTime('yyyy-mm-dd hh:nn', LSn.Modified));
      end;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TShellListView.SetRootFolder(const AValue: string);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 순환 갱신 방지: 동일 경로이면 즉시 반환(트리-리스트 동기 시 무한루프 차단) }
  if FRootFolder = AValue then
  begin
    Exit;
  end;

  FRootFolder := AValue;
  ReloadItems;

  if Assigned(FOnFolderChanged) then
  begin
    FOnFolderChanged(Self);
  end;
end;

procedure TShellListView.SetFileMask(const AValue: string);
begin
  if FFileMask = AValue then
  begin
    Exit;
  end;

  FFileMask := AValue;
  RefilterItems;
end;

procedure TShellListView.SetNameFilter(const AValue: string);
begin
  if FNameFilter = AValue then
  begin
    Exit;
  end;

  FNameFilter := AValue;
  RefilterItems;
end;

procedure TShellListView.SetShowFolders(AValue: Boolean);
begin
  if FShowFolders = AValue then
  begin
    Exit;
  end;

  FShowFolders := AValue;
  RefilterItems;
end;

procedure TShellListView.SetShowParentItem(AValue: Boolean);
begin
  if FShowParentItem = AValue then
  begin
    Exit;
  end;

  FShowParentItem := AValue;
  RefilterItems;
end;

function TShellListView.HasParentFolder: Boolean;
begin
  { 주의: 셸 네임스페이스에 물어야 한다 — 드라이브 루트('C:\')의 부모는 「내 PC」이지 없음이
    아니다. 경로 문자열을 자르는 옛 판정은 거기서 False 를 주어 <c>..</c> 줄을 내지 않았다. }
  Result := (FRootFolder <> '') and (ShellParentOf(FRootFolder) <> '');
end;

procedure TShellListView.SetShowFiles(AValue: Boolean);
begin
  if FShowFiles = AValue then
  begin
    Exit;
  end;

  FShowFiles := AValue;
  ReloadItems;
end;

function TShellListView.ItemIconBitmap(AIndex: Integer): ID2D1Bitmap;
begin
  Result := nil;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 디바이스 세대 변화(디바이스 로스/재생성) 감지 → 아이콘 캐시 무효화.
    RenderTarget in-place 재생성으로 D2D 포인터는 불변 → DeviceGeneration 으로 감지. }
  if Assigned(D2D) and (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    FLastDeviceGen := D2D.DeviceGeneration;
    FIconCache.Invalidate;
  end;

  if not Assigned(D2D) then
  begin
    Exit;
  end;

  { 주의: <c>..</c> 줄은 셸 노드가 없다 — 폴더 아이콘을 속성만으로 물어 쓴다(디스크를 보지 않는다). }
  if FHasParentRow and (AIndex = 0) then
  begin
    if FParentIconIndex < 0 then
    begin
      var LInfo: TSHFileInfo;
      FillChar(LInfo, SizeOf(LInfo), 0);

      if SHGetFileInfo('folder', FILE_ATTRIBUTE_DIRECTORY, LInfo, SizeOf(LInfo),
        SHGFI_SYSICONINDEX or SHGFI_SMALLICON or SHGFI_USEFILEATTRIBUTES) <> 0 then
      begin
        FParentIconIndex := LInfo.iIcon;
      end;
    end;

    if FParentIconIndex >= 0 then
    begin
      Result := FIconCache.IconBitmap(FParentIconIndex, MulDiv(16, CurrentPPI, 96), D2D);
    end;

    Exit;
  end;

  if not (Items[AIndex].Data is TShellNode) then
  begin
    Exit;
  end;

  var LSize := 16;

  if ViewStyle = lvsLargeIcon then
  begin
    LSize := 32;
  end;

  Result := FIconCache.IconBitmap(
    TShellNode(Items[AIndex].Data).SysIconIndex,
    MulDiv(LSize, CurrentPPI, 96),
    D2D);
end;

function TShellListView.SelectedPath: string;
begin
  Result := '';
  if (SelectedIndex < 0) or (SelectedIndex >= Count) then
  begin
    Exit;
  end;

  if Items[SelectedIndex].Data is TShellNode then
  begin
    Result := TShellNode(Items[SelectedIndex].Data).PathName;
  end;
end;

function TShellListView.SelectedPaths: TArray<string>;
begin
  Result := [];

  for var I in SelectedIndices do
  begin
    if Items[I].Data is TShellNode then
    begin
      Result := Result + [TShellNode(Items[I].Data).PathName];
    end;
  end;
end;

procedure TShellListView.GoUp;
begin
  if FRootFolder = '' then
  begin
    Exit;
  end;

  { 주의: <b>한 단계는 셸 네임스페이스가 정한다</b>. 경로 문자열을 자르면
    <c>C:\</c> 에서 「내 PC」를 건너뛰고 바탕화면으로 <b>두 단계</b> 올라간다
    (<c>C:\Users</c> → <c>C:\</c> → <b>바탕화면</b>). 자세한 근거는
    <see cref="ShellParentOf"/> 의 설명에 있다. }
  RootFolder := ShellParentOf(FRootFolder);
end;

procedure TShellListView.RefreshFolder;
begin
  ReloadItems;
end;

procedure TShellListView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 주의: <c>..</c> 를 <b>좌표로</b> 받는다.
    <see cref="DblClick"/> 는 <c>SelectedIndex</c> 에 기대는데, 그 값이 이 줄을 가리키지
    <b>않는</b> 순간이 있다 — 그러면 조용히 아무 일도 일어나지 않는다. 눌린 자리는 어긋날 수
    없으므로 이쪽을 <b>주된 길</b>로 둔다(<c>DblClick</c> 쪽은 키보드 경로를 위해 남긴다). }
  if FHasParentRow and (AButton = mbLeft) and (ssDouble in AShift) and (IndexAt(AX, AY) = 0) then
  begin
    GoUp;

    Exit;
  end;

  if (AButton <> mbRight) or (not FAllowShellMenu) then
  begin
    Exit;
  end;

  { 주의: 오른쪽 클릭은 선택을 옮기지 않는다 — 눌린 항목을 먼저 선택해야 메뉴 대상이 맞는다.
    그대로 두면 A 가 선택된 채 B 를 눌러 「삭제」를 고르면 A 가 지워진다. 빈 곳이면 메뉴를 띄우지 않는다. }
  var LHit := IndexAt(AX, AY);
  if LHit < 0 then
  begin
    Exit;
  end;

  SelectedIndex := LHit;

  var LPath := SelectedPath;
  if LPath = '' then
  begin
    Exit;
  end;

  var LPt := ClientToScreen(Point(AX, AY));
  ShowShellContextMenu(Handle, LPath, LPt.X, LPt.Y);
end;

procedure TShellListView.DblClick;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: <c>..</c> 줄 — 셸 노드가 없으므로 아래 판정에 걸리지 않는다. 여기서 먼저 받는다.
    주의: <b>인덱스가 아니라 <u>내용</u>으로 가른다</b>: 셸 노드가 없는 줄은 이것뿐이다.
    <c>SelectedIndex = 0</c> 으로 보던 판은 선택이 그 줄에 있지 <b>않은</b> 순간(더블클릭의
    두 번째 누름에서 선택이 아직 옮겨지지 않은 경우 등)에 조용히 새어 나갔다. }
  if FHasParentRow and (SelectedIndex >= 0) and (SelectedIndex < Count) and
    not (Items[SelectedIndex].Data is TShellNode) then
  begin
    GoUp;

    Exit;
  end;

  if (SelectedIndex >= 0) and (SelectedIndex < Count) then
  begin
    var LItem := Items[SelectedIndex];

    if LItem.Data is TShellNode then
    begin
      var LNode := TShellNode(LItem.Data);

      if LNode.IsFolder then
      begin
        { 폴더: 진입(RootFolder 변경) — inherited 호출 안 함(OnItemDblClick 억제) }
        RootFolder := LNode.PathName;
        Exit;
      end;

      { 파일 실행은 opt-in 이다. 꺼져 있으면 OnItemDblClick 만 발생시킨다. }
      if FAllowExecute and ShellExecuteItem(LNode.PathName) then
      begin
        Exit;
      end;
    end;
  end;

  { 파일 또는 선택 없음: 기본 동작(OnItemDblClick 발생) }
  inherited;
end;

{$ENDREGION}


{ ---- SCShellTreeComboBox ---- }


{$REGION 'TShellVisibility'}
constructor TShellVisibility.Create(ATree: TShellTreeView);
begin
  inherited Create(ATree);
  FTree := ATree;
end;

function TShellVisibility.GetShowLinux: Boolean;
begin
  Result := FTree.FShowLinux;
end;

function TShellVisibility.GetShowMobileDevices: Boolean;
begin
  Result := FTree.FShowMobileDevices;
end;

function TShellVisibility.GetShowNetwork: Boolean;
begin
  Result := FTree.FShowNetwork;
end;

procedure TShellVisibility.SetShowLinux(const AValue: Boolean);
begin
  FTree.SetShowLinux(AValue);
end;

procedure TShellVisibility.SetShowMobileDevices(const AValue: Boolean);
begin
  FTree.SetShowMobileDevices(AValue);
end;

procedure TShellVisibility.SetShowNetwork(const AValue: Boolean);
begin
  FTree.SetShowNetwork(AValue);
end;
{$ENDREGION}

{$REGION 'TShellTreeView'}
constructor TShellTreeView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAsyncLoad := True;
  FAlive := TAsync.NewAliveToken;
  FIconCache := TShellIconCache.Create;
  ShowHeader := False;

  // 평면 프로퍼티를 OI 에서 그룹핑하는 위임 서브객체. 값은 F필드/사설 세터에 위임한다.
  FVisibility := TShellVisibility.Create(Self);
end;

destructor TShellTreeView.Destroy;
begin
  { 주의: 표식을 먼저 내린다 — 아직 돌고 있는 워커의 결과가 이 뒤에 도착해도 아무것도 만지지
    않는다. 토큰은 참조 카운트로 살아 있으므로 그 콜백이 안전하게 읽고 물러난다. }
  FAlive.Alive := False;

  if Assigned(FShellList) then
  begin
    FShellList.RemoveFreeNotification(Self);
  end;

  FShellList := nil;
  FreeAndNil(FEnumerated);
  FreeAndNil(FVisibility);
  FreeAndNil(FIconCache);
  inherited Destroy;
end;

procedure TShellTreeView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbRight) or (not FAllowShellMenu) then
  begin
    Exit;
  end;

  { inherited 가 이미 눌린 노드를 선택했으므로 SelectedPath 가 대상이 맞다. }
  var LPath := GetSelectedPath;
  if LPath = '' then
  begin
    Exit;
  end;

  var LPt := ClientToScreen(Point(AX, AY));
  ShowShellContextMenu(Handle, LPath, LPt.X, LPt.Y);
end;

function TShellTreeView.CheckedPaths: TArray<string>;
begin
  var LNodes := CheckedNodes;
  SetLength(Result, Length(LNodes));

  var LCount := 0;
  for var LNode in LNodes do
  begin
    if LNode.Data is TShellNode then
    begin
      Result[LCount] := TShellNode(LNode.Data).PathName;
      Inc(LCount);
    end;
  end;

  { 셸 노드가 아닌 항목(가상 루트 등)은 경로가 없어 건너뛰었다 — 실제로 채운 만큼만 남긴다. }
  SetLength(Result, LCount);
end;

function TShellTreeView.SelectedPaths: TArray<string>;
begin
  var LNodes := SelectedNodes;
  SetLength(Result, Length(LNodes));

  var LCount := 0;
  for var LNode in LNodes do
  begin
    if LNode.Data is TShellNode then
    begin
      Result[LCount] := TShellNode(LNode.Data).PathName;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

{ APath 가 AFolder 아래(또는 그 자신)인가 — 글자만 견주면 <c>C:\Work</c> 가 <c>C:\Works</c> 에
  걸린다. 경계(구분자)까지 함께 본다. }
function PathIsWithin(const APath, AFolder: string): Boolean;
begin
  if AFolder = '' then
  begin
    Exit(False);
  end;

  var LFolder := ExcludeTrailingPathDelimiter(AFolder);

  if SameText(APath, LFolder) then
  begin
    Exit(True);
  end;

  Result := APath.ToLower.StartsWith(IncludeTrailingPathDelimiter(LFolder).ToLower);
end;

// 파일 시스템 경로가 <b>아닌</b> 셸 통인가 — 「내 PC」·「라이브러리」·「제어판」처럼 안으로는
// 들어갈 수 있지만 자기 경로는 없는 노드.
//
// 주의: <b>빈 문자열만 보면 안 된다</b>. 「내 PC」의 경로는 <c>''</c> 가 아니라
//   <c>::</c> 로 시작하는 CLSID 다. 빈 문자열만 통으로 치면
//   <see cref="TShellTreeView.SelectPath"/> 는 <b>드라이브 안의 어떤 폴더도 찾지 못한다</b> —
//   첫 겹에서 「내 PC」를 열지 못하고 그대로 물러나기 때문이다.
//
// 주의: <b>이 주석을 중괄호로 감싸지 말 것</b> — CLSID 를 그대로 적으면 그 안의 닫는 중괄호가
//   주석을 <b>거기서 끝내</b> 엉뚱한 줄에서 파스 에러가 난다(같은 날 실측).
function IsShellContainer(const APath: string): Boolean;
begin
  Result := (APath = '') or APath.StartsWith('::');
end;

function TShellTreeView.SelectPath(const APath: string): Boolean;
begin
  Result := False;

  if APath = '' then
  begin
    Exit;
  end;

  { 주의: 뿌리를 아직 읽고 있으면 <b>기억해 두고 물러난다</b> — 지금 걸어도 노드가 없어 빈손으로
    돌아가고, 그러면 폴더 고르개가 매번 맨 위에서 열린다. 적재가 끝나는 자리에서 다시 부른다. }
  if FLoading then
  begin
    FPendingSelect := APath;

    Exit;
  end;

  var LTarget := ExcludeTrailingPathDelimiter(APath);
  var LLevel := RootNodes;
  var LFound: TTreeNode := nil;

  { 한 겹씩 내려간다. 각 겹에서 목표를 품은 노드를 찾고, 없으면 경로 없는 특별 노드를 열어 본다. }
  for var LDepth := 0 to 63 do
  begin
    var LNext: TTreeNode := nil;

    for var I := 0 to LLevel.Count - 1 do
    begin
      var LNode := LLevel[I];

      if not (LNode.Data is TShellNode) then
      begin
        Continue;
      end;

      if PathIsWithin(LTarget, TShellNode(LNode.Data).PathName) then
      begin
        LNext := LNode;

        Break;
      end;
    end;

    { 이 겹에 목표로 가는 길이 없다 — 「내 PC」처럼 경로가 없는 통을 열어 그 안에서 다시 본다. }
    if not Assigned(LNext) then
    begin
      var LOpened := False;

      for var I := 0 to LLevel.Count - 1 do
      begin
        var LNode := LLevel[I];

        if (LNode.Data is TShellNode) and IsShellContainer(TShellNode(LNode.Data).PathName) and
          (LNode.Children.Count = 0) then
        begin
          DoNodeExpand(LNode);
          LNode.Expanded := True;
          LOpened := True;
        end;
      end;

      if not LOpened then
      begin
        Break;
      end;

      { 방금 연 통들의 자식을 이 겹에 이어 다시 찾는다 — 통이 하나라는 보장은 없지만
        드라이브를 품은 것은 「내 PC」 하나뿐이라 첫 번째로 찾아지는 것이 답이다. }
      for var I := 0 to LLevel.Count - 1 do
      begin
        var LNode := LLevel[I];

        for var J := 0 to LNode.Children.Count - 1 do
        begin
          var LChild := LNode.Children[J];

          if (LChild.Data is TShellNode) and
            PathIsWithin(LTarget, TShellNode(LChild.Data).PathName) then
          begin
            LNext := LChild;

            Break;
          end;
        end;

        if Assigned(LNext) then
        begin
          Break;
        end;
      end;

      if not Assigned(LNext) then
      begin
        Break;
      end;
    end;

    LFound := LNext;

    if SameText(ExcludeTrailingPathDelimiter(TShellNode(LNext.Data).PathName), LTarget) then
    begin
      Break;
    end;

    { 아직 목표가 아니다 — 한 겹 더 내려가려면 지금 노드를 채워야 한다. }
    DoNodeExpand(LNext);
    LNext.Expanded := True;
    LLevel := LNext.Children;

    if LLevel.Count = 0 then
    begin
      Break;
    end;
  end;

  if not Assigned(LFound) then
  begin
    Exit;
  end;

  { 주의: 목록을 먼저 다시 세운다 — 방금 코드로 펼친 것이 표시 목록에 들어간 뒤라야 고를 수 있다
    (<c>SelectNode</c> 는 목록에 없는 노드를 그냥 무시한다). }
  BuildFlatList;
  SelectNode(LFound);

  Result := SameText(ExcludeTrailingPathDelimiter(TShellNode(LFound.Data).PathName), LTarget);
end;

function TShellTreeView.GetSelectedPath: string;
begin
  Result := '';
  var LNode := GetSelectedNode;

  if (LNode <> nil) and (LNode.Data is TShellNode) then
  begin
    Result := TShellNode(LNode.Data).PathName;
  end;
end;

// 바탕화면 루트의 자식 중 트리에 표시할지 여부(탐색기식 큐레이션).
// 휴지통·제어판·즐겨찾기는 항상 숨기고, 네트워크/Linux/휴대기기는 옵션에 따른다.
function TShellTreeView.AcceptDesktopNode(ANode: TShellNode): Boolean;
begin
  case ANode.SpecialKind of
    sikRecycleBin,
    sikControlPanel,
    sikQuickAccess:
    begin
      Result := False;
    end;

    sikNetwork:
    begin
      Result := FShowNetwork;
    end;

    sikLinux:
    begin
      Result := FShowLinux;
    end;

    sikOther:
    begin
      Result := FShowMobileDevices;
    end;
  else
    Result := True;   // sikThisPC, sikNormal
  end;
end;

procedure TShellTreeView.SetRootFolder(const AValue: string);
var
  { 완료 콜백이 캡처한다 — 인라인 변수는 캡처할 수 없다. }
  LGen: Integer;
begin
  FRootFolder := AValue;
  SelectedIndex := -1;
  ScrollTop := 0;
  RootNodes.Clear;

  if FEnumerated <> nil then
  begin
    FEnumerated.Clear;
  end;

  Inc(FLoadGen);
  LGen := FLoadGen;

  if not FAsyncLoad then
  begin
    FLoading := False;

    var LKids := EnumShellChildren(AValue, False);
    try
      FillRootNodes(LKids);
    finally
      LKids.Free;
    end;

    DoLoaded;

    Exit;
  end;

  { 뿌리를 비운 채로 한 번 그린다 — 옛 폴더의 나무가 남아 있으면 지금 뿌리로 읽힌다. }
  BuildFlatList;
  Invalidate;

  FLoading := True;
  EnumShellChildrenAsync(AValue, False, FAlive,
    procedure(AItems: TObjectList<TShellNode>)
    begin
      { 주의: 그 사이 더 새 요청이 있었다 — 늦게 온 옛 결과로 덮으면 화면이 뒤로 간다. }
      if LGen <> FLoadGen then
      begin
        Exit;
      end;

      FLoading := False;
      FillRootNodes(AItems);
      DoLoaded;

      { 주의: 적재를 기다리다 미뤄 둔 「이 폴더를 골라 둬라」를 이제 처리한다 — 뿌리가 없던
        시점에 부른 SelectPath 는 아무것도 찾지 못하고 False 를 돌려주었을 뿐이다. }
      if FPendingSelect <> '' then
      begin
        var LWanted := FPendingSelect;
        FPendingSelect := '';
        SelectPath(LWanted);
      end;
    end);
end;

procedure TShellTreeView.DoLoaded;
begin
  if Assigned(FOnLoaded) then
  begin
    FOnLoaded(Self);
  end;
end;

procedure TShellTreeView.FillRootNodes(AKids: TObjectList<TShellNode>);
begin
  AKids.OwnsObjects := False;

  for var LSn in AKids do
  begin
    // 바탕화면 루트('')에서만 탐색기식 큐레이션 필터 적용. 일반 폴더는 전부 표시.
    if (FRootFolder = '') and not AcceptDesktopNode(LSn) then
    begin
      LSn.Free;   // 트리로 소유 이전하지 않은 노드는 직접 해제(OwnsObjects=False)
      Continue;
    end;

    var LNode := RootNodes.Add(LSn.DisplayName);
    LNode.Data := LSn;
    LNode.OwnsData := True;
  end;

  BuildFlatList;
  Invalidate;
end;

procedure TShellTreeView.SetShowLinux(AValue: Boolean);
begin
  if FShowLinux = AValue then
  begin
    Exit;
  end;

  FShowLinux := AValue;

  if FRootFolder = '' then
  begin
    SetRootFolder('');
  end;
end;

procedure TShellTreeView.SetShowMobileDevices(AValue: Boolean);
begin
  if FShowMobileDevices = AValue then
  begin
    Exit;
  end;

  FShowMobileDevices := AValue;

  if FRootFolder = '' then
  begin
    SetRootFolder('');
  end;
end;

procedure TShellTreeView.SetShowNetwork(AValue: Boolean);
begin
  if FShowNetwork = AValue then
  begin
    Exit;
  end;

  FShowNetwork := AValue;

  if FRootFolder = '' then
  begin
    SetRootFolder('');
  end;
end;

procedure TShellTreeView.SetShellList(AValue: TShellListView);
begin
  if FShellList = AValue then
  begin
    Exit;
  end;

  if Assigned(FShellList) then
  begin
    FShellList.RemoveFreeNotification(Self);
  end;

  FShellList := AValue;

  if Assigned(FShellList) then
  begin
    FShellList.FreeNotification(Self);
  end;
end;

procedure TShellTreeView.Notification(AComponent: TComponent;
  AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if (AOperation = opRemove) and (AComponent = FShellList) then
  begin
    FShellList := nil;
  end;
end;

function TShellTreeView.GetNodeHasChildren(ANode: TTreeNode): Boolean;
begin
  Result := (ANode.Data is TShellNode) and TShellNode(ANode.Data).IsFolder;
end;

function TShellTreeView.NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap;
begin
  Result := nil;

  { 디바이스 세대 변화(디바이스 로스/재생성) 감지 → 아이콘 캐시 무효화.
    RenderTarget 은 in-place 재생성되어 D2D 포인터는 불변이므로 DeviceGeneration 으로 감지. }
  if Assigned(D2D) and (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    FLastDeviceGen := D2D.DeviceGeneration;
    FIconCache.Invalidate;
  end;

  if (ANode.Data is TShellNode) and Assigned(D2D) then
  begin
    Result := FIconCache.IconBitmap(
      TShellNode(ANode.Data).SysIconIndex,
      MulDiv(16, CurrentPPI, 96),
      D2D);
  end;
end;

procedure TShellTreeView.DoNodeClick(ANode: TTreeNode);
begin
  inherited DoNodeClick(ANode);

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;

  { FShellList 가 있을 때만 SelectedPath(노드 탐색 비용) 계산 }
  if Assigned(FShellList) then
  begin
    FShellList.RootFolder := SelectedPath;
  end;
end;

procedure TShellTreeView.DoNodeExpand(ANode: TTreeNode);
begin
  inherited DoNodeExpand(ANode);

  if (ANode.Children.Count = 0) and (ANode.Data is TShellNode) then
  begin
    { 주의: 하위 폴더가 없는 폴더는 펼칠 때마다 자식이 0 이라 매번 디스크를 다시 읽는다(네트워크 폴더에서는
      펼침 단추를 누를 때마다 멈춘다). 한 번 읽은 폴더는 적어 두고 다시 읽지 않는다. 루트를 다시 채우면 지운다. }
    var LPath := TShellNode(ANode.Data).PathName;
    if FEnumerated = nil then
    begin
      FEnumerated := TDictionary<string, Boolean>.Create;
    end;

    if FEnumerated.ContainsKey(LPath) then
    begin
      Exit;
    end;

    FEnumerated.AddOrSetValue(LPath, True);

    var LKids := EnumShellChildren(LPath, False);
    try
      LKids.OwnsObjects := False;

      for var LSn in LKids do
      begin
        var LChild := ANode.AddChild(LSn.DisplayName);
        LChild.Data := LSn;
        LChild.OwnsData := True;
      end;

      { 주의: 자식은 <b>지금</b> 생겼다 — 부모를 체크한 시점에는 없었으므로 전파가 닿지 않았다.
        채운 직후 다시 도장을 찍지 않으면, 체크된 폴더를 펼쳤을 때 안이 전부 비어 있고
        부모의 체크 표시도 집계 규칙에 따라 조용히 풀린다.
        주의: 조건을 달지 않는다 — Checked 게터는 이미 자식을 집계하므로 방금 채운 자식(전부
        해제 상태)을 보고 False 를 돌려준다. 저장된 값을 도로 찍는 이 호출 자체가 판별이다. }
      ANode.ApplyCheckToChildren;
    finally
      LKids.Free;
    end;
  end;
end;
{$ENDREGION}


{ ---- Vcl.Shell.ShellCtrls ---- }


type
  // 셸 트리는 OnNodeDblClick 을 공개하지 않는다 — 키보드 Enter 를 받으려고 연다.
  TShellTreeAccess = class(TShellTreeView);

{$REGION 'TShellTreeComboBox'}
constructor TShellTreeComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 주의: 경로는 고르는 것이지 치는 것이 아니다 — 손으로 친 값을 받으면 존재·권한·형식 검사가
    이 칸의 일이 된다. }
  ReadOnly := True;

  FTree := TShellTreeView.Create(Self);

  { 주의: <b>Parent 를 여기서 주지 않는다</b> — 드롭다운이 열릴 때 팝업이 데려간다(그 전에 붙이면
    칸 옆에 트리가 그대로 보인다). 수명은 Owner 인 이 컨트롤이 갖는다. }
  FTree.OnChange := TreeChanged;
  { 주의: 키보드로도 고를 수 있어야 한다 — OnChange 는 마우스 클릭에서만 오고, 트리의 Enter 는 두 번 누르기로 간다.
    그것을 받지 않으면 화살표로 폴더를 찾아 Enter 를 눌러도 아무것도 정해지지 않았다. }
  TShellTreeAccess(FTree).OnNodeDblClick := TreeNodeDblClick;

  DropdownControl := FTree;
  DropdownHeight := 320;
end;

function TShellTreeComboBox.IsTextStored: Boolean;
begin
  Result := False;
end;

procedure TShellTreeComboBox.SetPath(const AValue: string);
begin
  if SameText(FPath, AValue) then
  begin
    Exit;
  end;

  FPath := AValue;

  { 칸에는 <b>전체 경로</b>를 적는다 — 폴더 이름만 적으면 같은 이름이 여럿일 때 어디인지 모른다. }
  Text := FPath;
end;

function TShellTreeComboBox.KeysGoToDropdown: Boolean;
begin
  Result := True;
end;

procedure TShellTreeComboBox.ShowDropdown;
begin
  { 주의: <b>뿌리는 여기서 채운다</b> — 아무도 <c>RootFolder</c> 를 넣어 주지 않으면 트리는
    <b>빈 채로 열린다</b>(생성자는 트리를 만들기만 했다). 컴파일도 통과하고 예외도 없이
    드롭다운만 비어 있어 오래 드러나지 않았다.
    주의: 생성자가 아니라 <b>처음 열 때</b>인 까닭: 한 번도 열지 않는 폼에서까지 셸 열거 값을
    치를 이유가 없다. 두 번째부터는 노드가 있으므로 다시 읽지 않는다. }
  if not FRootRequested then
  begin
    FRootRequested := True;
    FTree.RootFolder := '';
  end;

  { 주의: <b>열기 <u>전에</u> 고른다</b> —<c>inherited</c> 는 자체 모달 루프를
    돌아 <b>닫힐 때까지 돌아오지 않는다</b>. 뒤에 두면 사용자가 이미 고르고 닫은 다음에야
    선택이 바뀐다.
    주의: 그러지 않으면 늘 맨 위에서 시작해, 깊은 폴더를 쓰는 사람은 열 때마다 같은 길을 다시
    내려가야 한다.
    주의: 뿌리를 방금 요청했으면 트리는 아직 읽는 중이다 — <c>SelectPath</c> 가 그 경로를
    기억해 두었다가 적재가 끝난 자리에서 스스로 다시 고른다. }
  if (FPath <> '') and TDirectory.Exists(FPath) then
  begin
    FTree.SelectPath(FPath);
  end;

  inherited;
end;

procedure TShellTreeComboBox.TreeNodeDblClick(ANode: TTreeNode);
begin
  TreeChanged(FTree);
end;

procedure TShellTreeComboBox.TreeChanged(ASender: TObject);
begin
  var LPath := FTree.SelectedPath;

  { 폴더가 아닌 것(특별 노드)을 눌렀다 — 고를 값이 아니므로 열어 둔 채로 둔다. }
  if (LPath = '') or not TDirectory.Exists(LPath) then
  begin
    Exit;
  end;

  FPath := LPath;
  Text := FPath;

  { 값을 확정하고 닫는다 — 폴더를 고르는 일에 「확인」을 한 번 더 누를 이유가 없다. }
  AcceptDropdownValue(FPath);

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;
{$ENDREGION}


var
  ShellCtrlsResStrings: array[0..0] of TResStringItem;

initialization
  ShellCtrlsResStrings[0].Res := @SShellCoreEnumFailedFormat; ShellCtrlsResStrings[0].Name := 'SShellCoreEnumFailedFormat';
  RegisterLangStrings('Vcl.Shell.ShellCtrls', ShellCtrlsResStrings);
  { Vcl.Shell.ShellCtrls }

  { 형식 이름 캐시는 처음 쓸 때 만든다(ShellTypeNameOf). 여기서는 할 일이 없지만
    finalization 은 initialization
  { 캐시와 잠금을 여기서 만든다 — 처음 쓸 때 만들면 두 스레드가 동시에 만들 수 있다. }
  GTypeNameLock := TObject.Create;
  GTypeNameCache := TDictionary<string, string>.Create;


finalization
  GIconIndices.Free;
  { Vcl.Shell.ShellCtrls }

  FreeAndNil(GTypeNameCache);
  FreeAndNil(GTypeNameLock);
  UnregisterLangStrings(ShellCtrlsResStrings);

end.
