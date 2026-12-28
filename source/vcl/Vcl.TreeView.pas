/// <summary>
///   D2D 기반 범용 트리뷰. TScrollControl 상속, 가변 높이 노드.
/// </summary>
unit Vcl.TreeView;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.UITypes,
  System.SysUtils,
  Vcl.Clipbrd,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.Generics.Defaults,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.D2D1,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Direct2D,
  Vcl.Edit,        { TEdit — 노드 이름 인플레이스 편집기(AllowNodeEdit) }
  Vcl.Glyphs,      { TExpandGlyphKind — ExpandGlyphKind 프로퍼티 타입 }
  Vcl.ImgList,
  Vcl.Canvas,      { TCanvasBase — IPrintable.PrintPage 의 캔버스 }
  Vcl.Printers,       { IPrintable — 인쇄 계약 }
  Vcl.ScrollControl,
  Vcl.WinXCtrls,
  Vcl.Themes,
  Vcl.EditTarget,     { IEditTarget }
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

resourcestring
  STreeViewJsonNodeEmpty = '트리 JSON 노드가 비어 있습니다.';
  STreeViewJsonParseFailed = '트리 JSON 파싱 실패: %s';
  STreeViewJsonParseFailedGeneric = '트리 JSON 파싱에 실패했습니다.';
  STreeViewJsonRootNotArray = '트리 JSON 최상위가 배열이 아닙니다.';
  STreeViewJsonFileNotFound = '트리 JSON 파일이 없습니다: %s';

type
  /// <summary>트리뷰 직렬화·구조 조작 오류.</summary>
  ETreeViewError = class(Exception);

  TTreeNode = class;
  TCustomTreeView = class;

  TTreeNodes = class;

  /// <summary>노드 둘의 차례. 음수면 왼쪽이 먼저.</summary>
  TTreeNodeCompare = reference to function(ALeft, ARight: TTreeNode): Integer;

  /// <summary>
  ///   범용 트리 노드. 서브클래스에서 도메인별 필드를 추가합니다.
  /// </summary>
  TTreeNode = class(TCollectionItem)
  private
    FBadge: string;
    FBold: Boolean;
    FChecked: Boolean;
    FChildren: TTreeNodes;
    FData: TObject;
    FExpanded: Boolean;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FOwnsData: Boolean;
    FSelected: Boolean;
    FSubText: string;
    FTag: NativeInt;
    FText: string;
    // 마지막으로 그릴 때 글자가 말줄임으로 잘렸는가 — 트리가 그리면서 적고, 힌트가 읽는다(ShowTruncatedHints).
    FTextTruncated: Boolean;
    // 잰 글자 폭과, 그것을 잰 때의 트리 측정 세대(0 = 아직 재지 않았다). CalcContentWidth 참조.
    FTextWidth: Integer;
    FTextWidthStamp: Cardinal;
    function  GetChecked: Boolean;
    function  GetCheckState: TCheckGlyphState;
    function  GetDepth: Integer;
    function  GetParent: TTreeNode;
    procedure SetBadge(const AValue: string);
    procedure SetChecked(AValue: Boolean);
    procedure SetChildren(AValue: TTreeNodes);
    procedure SetExpanded(AValue: Boolean);
    procedure SetBold(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetSubText(const AValue: string);
    procedure SetText(const AValue: string);
    /// <summary>이 노드를 담고 있는 트리 컨트롤(컬렉션 주인을 거슬러 올라가 찾는다). 아직 어디에도
    ///   붙지 않았으면 nil.</summary>
    function  TreeView: TCustomTreeView;
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>이 노드 아래에 자식을 하나 추가합니다.</summary>
    /// <param name="AText">본문 텍스트.</param>
    /// <param name="ASubText">부가 텍스트(선택).</param>
    /// <returns>추가된 자식 노드.</returns>
    function AddChild(const AText: string; const ASubText: string = ''): TTreeNode; virtual;
    /// <summary>
    ///   자기 자신의 저장된 체크 상태를 자손 전체에 다시 도장 찍는다.
    /// </summary>
    /// <remarks>
    ///   주의: 자식을 <b>나중에</b> 채우는 트리(<see cref="TShellTreeView"/> 처럼 펼칠 때 비로소
    ///   자식이 생기는 경우)를 위한 것이다. <see cref="Checked"/> 세터는 <b>그 시점에 존재하는</b>
    ///   자손에만 전파하므로, 뒤늦게 추가된 자식은 부모가 체크돼 있어도 체크되지 않은 채 나온다.
    ///   자식을 채운 직후 이것을 부르면 맞춰진다.
    /// </remarks>
    procedure ApplyCheckToChildren;
    /// <summary>자식이 하나라도 있는지.</summary>
    function HasChildren: Boolean;

    /// <summary>
    ///   체크박스에 그릴 세 가지 상태 — 자손을 집계한 <b>파생값</b>이다(읽기 전용).
    ///   자식이 없으면 <see cref="Checked"/> 그대로, 자식이 있으면 전부 체크=<c>cgsChecked</c>,
    ///   하나도 없으면 <c>cgsUnchecked</c>, 섞여 있으면 <c>cgsIndeterminate</c>.
    /// </summary>
    property CheckState: TCheckGlyphState read GetCheckState;

    /// <summary>
    ///   호출측이 붙이는 사용자 객체. <see cref="OwnsData"/> 가 True 면 노드가 해제합니다.
    /// </summary>
    /// <remarks>주의: <c>TObject</c> 참조라 <c>.dfm</c> 에 실리지 않습니다 — 코드로만 다룹니다.</remarks>
    property Data: TObject read FData write FData;
    /// <summary>
    ///   루트에서의 깊이(루트 = 0). 부모 사슬로 <b>계산</b>합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 필드로 두지 않는다 — 그러면 노드를 옮길 때마다 자손 전체에 다시 도장을 찍어야 하고,
    ///   한 곳이라도 빠뜨리면 들여쓰기만 조용히 어긋난다.
    /// </remarks>
    property Depth: Integer read GetDepth;
    /// <summary>True 면 노드가 사라질 때 <see cref="Data"/> 도 함께 해제합니다.</summary>
    property OwnsData: Boolean read FOwnsData write FOwnsData;
    /// <summary>부모 노드. 루트 노드면 <c>nil</c>.</summary>
    property Parent: TTreeNode read GetParent;
    /// <summary>
    ///   다중 선택(<see cref="TCustomTreeView.MultiSelect"/>)에서 이 노드가 선택돼 있는지.
    /// </summary>
    /// <remarks>
    ///   주의: <c>MultiSelect</c> 가 <b>False</b> 면 이 값은 쓰이지 않는다 — 그때의 선택은
    ///   <see cref="TCustomTreeView.SelectedIndex"/> 하나뿐이다. 모드마다 진실원본이 하나여야
    ///   둘이 어긋나지 않는다.
    ///   <para>선택은 화면 상태라 <c>.dfm</c> 에 저장하지 않는다(published 아님).</para>
    /// </remarks>
    property Selected: Boolean read FSelected write FSelected;
    /// <summary>호출측이 자유롭게 쓰는 사용자 데이터. 컴포넌트는 해석하지 않습니다.</summary>
    property Tag: NativeInt read FTag write FTag;
  published
    /// <summary>줄 오른쪽 끝의 알약 배지 글자(문서 수 따위). 비우면 그리지 않는다.</summary>
    /// <remarks>주의: 글자는 배지 왼쪽까지만 쓴다 — 긴 이름이 배지 밑으로 들어가지 않게 말줄임이 먼저 온다.</remarks>
    property Badge: string read FBadge write SetBadge;
    /// <summary>
    ///   체크박스 상태. <see cref="TCustomTreeView.ShowCheckBoxes"/> 가 True 일 때 표시된다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>쓰면 자손 전체에 전파되고, 읽으면 자손을 집계한다.</b> 자식이 있는 노드에서
    ///   <c>Checked</c> 는 "자식이 전부 체크됐는가"를 돌려준다 — 자식 하나를 해제하면 부모도
    ///   자동으로 False 가 되고 <see cref="CheckState"/> 는 <c>cgsIndeterminate</c> 가 된다.
    ///   자기 자신만의 값이 필요하면 자식이 없는 잎 노드에서만 의미가 있다.
    /// </remarks>
    property Checked: Boolean read GetChecked write SetChecked default False;
    /// <summary>
    ///   본문 텍스트를 굵게 그립니다. "활성/현재" 항목을 나타내는 관용 표기입니다
    ///   (델파이 프로젝트 매니저가 활성 프로젝트를 굵게 그리는 것과 같은 용법).
    /// </summary>
    /// <remarks>선택(<see cref="Selected"/>)·체크와 독립입니다 — 선택은 사용자의 커서 위치이고
    ///   <c>Bold</c> 는 <b>데이터의 상태</b>를 나타냅니다.</remarks>
    property Bold: Boolean read FBold write SetBold default False;
    /// <summary>자식 노드. 폼 디자이너에서 단계별로 편집할 수 있습니다.</summary>
    property Children: TTreeNodes read FChildren write SetChildren;
    /// <summary>자식을 펼쳐 보일지. 자식이 없으면 아무 뜻도 없습니다.</summary>
    property Expanded: Boolean read FExpanded write SetExpanded default False;
    /// <summary>
    ///   이 노드 위에 머물 때 뜨는 툴팁. 비어 있으면 컨트롤 자신의 <c>Hint</c> 가 뜹니다.
    /// </summary>
    /// <remarks>
    ///   <para><see cref="THintWindow"/> 가 렌더하므로 <c>HintText</c> 로 지은
    ///   「제목 + 설명」 HTML 을 그대로 넣을 수 있습니다.</para>
    ///   <para>주의: <b>줄을 나누는 일은 넣는 쪽의 몫이다</b> — 힌트 창은 스스로 접지 않고
    ///   가장 긴 줄이 폭을 정한다. 긴 글을 그대로 넣으면 화면을 가로지르는 한 줄이 된다.
    ///   <c>HintText</c> 를 거치면 그 처리가 한 곳에서 끝난다.</para>
    ///   <para>주의: 힌트가 뜨려면 컨트롤의 <c>ShowHint</c> 가 유효해야 한다(기본값
    ///   <c>ParentShowHint</c>=True 로 폼에서 내려온다).</para>
    /// </remarks>
    property Hint: string read FHint write FHint;
    /// <summary>노드 아이콘의 SVG 레지스트리 이름. <c>ImageIndex</c> 가 유효하면 그쪽이 우선합니다.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>TTreeView.Images 의 아이콘 인덱스. -1(기본)이면 IconName 을 쓴다.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>본문 오른쪽(또는 아래)에 흐리게 붙는 부가 텍스트.</summary>
    property SubText: string read FSubText write SetSubText;
    /// <summary>노드에 표시할 본문 텍스트.</summary>
    property Text: string read FText write SetText;
  end;

  /// <summary>
  ///   <see cref="TTreeNode"/> 의 컬렉션. 폼 디자이너에서 트리를 만들고 편집할 수 있습니다.
  /// </summary>
  TTreeNodes = class(TControlOwnedCollection)
  private
    { 마지막 Update 뒤로 노드가 빠진 적이 있는가 — 자식 컬렉션은 그때만 표시 목록을 다시 만든다. }
    FRemovedSinceUpdate: Boolean;
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    { 주의: 항목이 부르는 <c>Changed</c> 를 <b>실제 다시 그리기로 잇는다</b>.
      이 재정의가 없어서 항목 값을 코드로 바꿔도 <b>화면은 그대로</b>였다 —
      <c>TCollection.Update</c> 기본 구현이 비어 있기 때문이다. }
    procedure Update(AItem: TCollectionItem); override;
  public
    { 주의: TCollection 의 기본 열거자는 TCollectionItem 을 준다 — for-in 을 쓰려면
      타입이 실린 열거자가 필요하다. }
    type
      TEnumerator = record
      private
        FCollection: TTreeNodes;
        FIndex: Integer;
        function  GetCurrent: TTreeNode;
      public
        function  MoveNext: Boolean;
        /// <summary>현재 노드.</summary>
        property Current: TTreeNode read GetCurrent;
      end;
  private
    function  GetItem(AIndex: Integer): TTreeNode;
    procedure SetItem(AIndex: Integer; AValue: TTreeNode);
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>빈 노드를 추가합니다.</summary>
    function  Add: TTreeNode; overload;
    /// <summary>본문·부가 텍스트를 지정해 노드를 추가합니다.</summary>
    function  Add(const AText: string; const ASubText: string = ''): TTreeNode; overload;
    /// <summary>for-in 순회를 지원합니다.</summary>
    function  GetEnumerator: TEnumerator;
    /// <summary>노드의 위치를 돌려줍니다. 이 컬렉션에 없으면 -1.</summary>
    function  IndexOf(ANode: TTreeNode): Integer;
    /// <summary>인덱스로 노드에 접근합니다.</summary>
    property Items[AIndex: Integer]: TTreeNode read GetItem write SetItem; default;
  end;

  TTreeNodeEvent = procedure(ANode: TTreeNode) of object;
  TTreeNodeContextMenuEvent = procedure(ANode: TTreeNode; AX, AY: Integer) of object;
  /// <summary>
  ///   끌어 옮기기를 <b>실행하기 전에</b> 받아 줄지 묻는 이벤트.
  /// </summary>
  /// <param name="ADragNode">끌고 있는 노드.</param>
  /// <param name="ANewParent">옮겨질 새 부모. <c>nil</c> 이면 루트로 옮긴다는 뜻입니다.</param>
  /// <param name="AIndex">새 부모 안에서 놓일 자리(0-based).</param>
  /// <param name="AAllow">받을지 여부. 들어올 때 <c>True</c> 이고, <c>False</c> 로 내리면 옮기지 않습니다.</param>
  /// <remarks>
  ///   주의: <b>옮겨진 뒤 되돌리지 말고 여기서 막으십시오</b> — 사후에 트리를 다시 만들면
  ///   한 프레임 동안 잘못된 배치가 화면에 보입니다.
  /// </remarks>
  TTreeNodeCanDropEvent = procedure(ADragNode, ANewParent: TTreeNode;
    AIndex: Integer; var AAllow: Boolean) of object;
  { a node's text drawn by the owner in ARect; ADone: the tree does not draw it }
  TTreeNodeDrawTextEvent = procedure(ANode: TTreeNode; ACanvas: TD2DCanvas; const ARect: TRect; var ADone: Boolean) of object;
  TTreeSearchEvent = procedure(Sender: TObject; const AText: string) of object;

  /// <summary>
  ///   D2D 범용 트리뷰 베이스. 노드 관리, 선택/호버, 키보드, 인라인 필터, D2D 페인트.
  /// </summary>
  TCustomTreeView = class(TScrollControl, IAccessibleControl, IPrintable, IEditTarget, IViewTarget)
  private
    FOnDrawNodeText: TTreeNodeDrawTextEvent;
    FAnimateCollapse: Boolean;      // 노드 펼침/접힘 시 reveal 애니메이션 사용 여부(기본 True)
    FAnimBlockH: Integer;           // 애니 대상 자식 블록의 전체 높이(콘텐츠 좌표, device px)
    FAnimBlockTop: Integer;         // 애니 대상 자식 블록의 시작 Y(콘텐츠 좌표, device px)
    FAnimContentWidth: Integer;     // 애니 시작 시점의 콘텐츠 폭(device px, UpdateAnimContentSize 기준값)
    FAnimExpandedContentH: Integer; // 애니 시작 시점의 "확장" 콘텐츠 전체 높이(콘텐츠 높이 트윈 기준값)
    FAnimExpanding: Boolean;        // True=펼침(progress 0→1), False=접힘(progress 1→0)
    FAnimNode: TTreeNode;         // 현재 애니메이션 중인 노드(비소유 참조). nil=애니 없음
    FAnimProgress: Single;          // 자식 블록 reveal 진행률(0=완전 접힘, 1=완전 펼침)
    FAllowDragReorder: Boolean;     // 드래그로 노드 순서를 바꿀 수 있는지(기본 False)
    FAllowNodeEdit: Boolean;        // F2 로 노드 이름을 고칠 수 있는지(기본 False)
    FEditNode: TTreeNode;         // 이름 편집 중인 노드(비소유 참조). nil=편집 아님
    FNodeEditor: TEdit;           // 이름 편집기. 처음 편집할 때 만든다(안 쓰면 만들지 않는다)
    FDragNode: TTreeNode;
    FDragStartY: Integer;
    { a node pressed where dragging it out may start (OnNodeDragOut), and where }
    FOutNode: TTreeNode;
    FOutStart: TPoint;
    FOnNodeDragOut: TTreeNodeEvent;
    FDropTargetIndex: Integer;
    FOnNodeCanDrop: TTreeNodeCanDropEvent;
    FOnNodeMoved: TTreeNodeEvent;
    FExpandBtn: TImageButton;
    FExpandGlyphKind: TExpandGlyphKind;
    FExpandMenu: Boolean;
    FExpandMenuOwn: TComponent;
    /// <summary>노드 아무 자리나 눌러도 펼침이 뒤집히는가(<see cref="ToggleOnNodeClick"/>).</summary>
    FToggleOnNodeClick: Boolean;
    { 마지막 누름이 토글·체크박스·빈 곳이었다 — 그 자리의 더블클릭은 고른 노드에 한 것이 아니다. }
    FPressedOffNode: Boolean;
    FIconTogglesExpand: Boolean;
    /// <summary>토글을 본문 색으로 그리는가(<see cref="ExpandGlyphStrong"/>).</summary>
    FExpandGlyphStrong: Boolean;
    FExpandGlyphSize: Integer;      // 확장/축소 토글 한 변(96DPI 논리 px). 0=TV_TOGGLE_SIZE
    FExpandGlyphGap: Integer;       // 토글 우측 ~ 아이콘 시작 간격(96DPI 논리 px). 0=TV_TOGGLE_GAP
    FExpandGlyphMargin: Integer;    // 루트 토글 왼쪽 여백(96DPI 논리 px). 0=TV_TOGGLE_MARGIN
    FFilterText: string;
    FFilteredNodes: TList<TTreeNode>;
    FFlatNodes: TList<TTreeNode>;
    { RebuildFlatFromCollection 재진입 방지 — 목록을 다시 만드는 도중에 컬렉션이
      다시 Changed 를 내면(상태글·필터) 끝없이 돈다. }
    FFlatRebuilding: Boolean;
    { 0 보다 크면 RebuildFlatFromCollection 을 미룬다 — ExpandAll/CollapseAll 이 노드마다
      Expanded 를 바꾸는 동안 목록을 매번 다시 만들지 않게(끝에서 BuildFlatList 한 번). }
    FFlatRebuildLock: Integer;
    { 글자 폭을 잰 조건(글꼴·배율)과 그 세대. 조건이 바뀌면 세대를 올려 노드에 적어 둔 폭을 전부 무효로 만든다. }
    FMeasureFontName: string;
    FMeasureFontSize: Integer;
    FMeasurePPI: Integer;
    FMeasureStamp: Cardinal;
    FPrintRowsPerPage: Integer;   // PreparePrint 가 잰 값 — PrintPage 가 그대로 쓴다
    FHeaderHeight: Integer;
    FDefaultLeafIcon: string;
    FHoverIndex: Integer;
    FImagesLink: TImageListLink;
    FIsDragging: Boolean;
    FMultiSelect: Boolean;
    FNodeIndent: Integer;
    FNodeHeight: Integer;
    FRootNodes: TTreeNodes;
    FScrollBarOverlay: Boolean;
    FSearchBox: TSearchBox;
    FSelAnchor: Integer;            // Shift+클릭/Shift+방향키 범위 선택의 기준 행(-1=없음)
    FSelectedIndex: Integer;
    FShowCheckBoxes: Boolean;
    FShowTruncatedHints: Boolean;
    FShowExpandCollapse: Boolean;
    FShowHeader: Boolean;
    FShowSearch: Boolean;
    FShowStatusBar: Boolean;
    FShowTreeLines: Boolean;
    FStatusHeight: Integer;
    FStatusText: string;

    { PaintNode(가상, 노드마다 호출되는 핫패스) 가 매번 캐스케이드를 다시 해석하지 않도록
      Paint 진입 시 1회만 부분(part) 스타일을 읽어 캐시하는 색상 필드. PaintNode 시그니처는
      virtual 공개 API 라 바꾸지 않는다 — Vcl.Grid 의 FCachedIndicatorOffset 류와 같은 관용구. }
    FPaintAccessoryFg: TColor;
    /// <summary>접기/펼치기 토글의 색 — <see cref="ExpandGlyphStrong"/> 이 정한다.</summary>
    FPaintToggleFg: TColor;
    FPaintHoverBg: TColor;
    FPaintNodeFg: TColor;
    FPaintSelBg: TColor;

    { 트리 연결선(ShowTreeLines) 계산 결과 — Paint 진입 시 표시 목록 전체를 한 번 훑어 채운다.
      노드마다 뒤쪽을 스캔하면 O(n²) 이 되므로 캐시한다. 표시 목록 인덱스와 1:1. }
    FPaintLineMask: TArray<UInt64>;      // 비트 k = 조상 레벨 k 자리에 세로선을 이어야 함
    FPaintLineSiblingAfter: TArray<Boolean>;  // 같은 부모 아래 뒤따르는 형제가 있는가(└ 인지 ├ 인지)

    FOnCheckClick: TTreeNodeEvent;
    FOnNodeContextMenu: TTreeNodeContextMenuEvent;
    FOnNodeDblClick: TTreeNodeEvent;
    FOnNodeExpand: TTreeNodeEvent;
    FOnNodeDelete: TTreeNodeEvent;
    FOnNodeEdited: TTreeNodeEvent;
    FOnNodeSelected: TTreeNodeEvent;
    FOnSearch: TTreeSearchEvent;
    FOnSelectionChange: TNotifyEvent;
    procedure SetDefaultLeafIcon(const AValue: string);
    function  IsDefaultLeafIconStored: Boolean;
    function  IsHeaderHeightStored: Boolean;
    function  IsNodeIndentStored: Boolean;
    function  IsRootNodesStored: Boolean;
    function  IsStatusHeightStored: Boolean;
    procedure SetStatusText(const AValue: string);
    procedure SetStatusHeight(AValue: Integer);
    procedure SetNodeIndent(AValue: Integer);
    procedure SetNodeHeight(AValue: Integer);

    procedure BuildFlatListRecursive(ANode: TTreeNode);
    { 커서 밑 노드의 <c>Hint</c> 를 툴팁으로 낸다. 노드에 힌트가 없으면 <b>처리하지 않고</b>
      inherited 로 넘겨 컨트롤 자신의 <c>Hint</c> 가 그대로 뜨게 둔다. }
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    /// <summary>reveal 애니메이션을 실제로 재생할 수 있는 상태인지 — <see cref="AnimateCollapse"/>=True
    ///   이고 핸들이 할당됐고 DFM 스트리밍(csLoading) 중이 아니어야 한다. False 면 즉시(현행) 전환한다.</summary>
    function  CanAnimateCollapse: Boolean;
    /// <summary>토글 대상 노드(<see cref="GetDisplayNodes"/>[AIndex])의 자식 블록 높이와 시작 Y 를
    ///   계산한다 — 그 노드 다음 행부터 더 깊은 Depth(자식·손자 등)인 연속 구간. 표시 목록이 이미
    ///   자식을 포함한(확장) 상태일 때 호출해야 한다.</summary>
    /// <param name="AIndex">표시 목록 상의 토글 대상 노드 행 인덱스.</param>
    /// <param name="ABlockTop">블록 시작 Y(콘텐츠 좌표, device px).</param>
    /// <param name="ABlockH">블록 전체 높이(device px). 자식이 없으면(필터로 모두 숨김 등) 0.</param>
    procedure ComputeAnimBlock(AIndex: Integer; out ABlockTop, ABlockH: Integer);
    procedure DoExpandBtnClick(Sender: TObject);
    procedure DoSearchTextChanged(const AText: string);
    /// <summary>이름 편집기의 포커스 이탈 — 값을 확정한다.</summary>
    procedure NodeEditorExit(Sender: TObject);
    /// <summary>이름 편집기의 키 처리 — Enter 확정, Esc 취소.</summary>
    procedure NodeEditorKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
    ///   없을 수 있어 첫 토글(<see cref="CanAnimateCollapse"/> 확인 이후) 시점에 지연 생성한다.</summary>
    /// <summary>진행 중인 reveal 애니메이션이 있으면 즉시 최종 상태로 확정한다 — 접힘 애니라면
    ///   <see cref="TTreeNode.Expanded"/>:=False 까지 반영하고, <see cref="BuildFlatList"/> 로 정확한
    ///   표시 목록·콘텐츠 크기를 맞춘다. <see cref="StartCollapseAnim"/> 의 OnDone(애니 자연 완료)과
    ///   <see cref="KeyDown"/> 진입부(키 입력으로 인한 조기 확정) 양쪽에서 공유한다. 애니가 없으면
    ///   아무 동작도 하지 않는다.</summary>
    procedure FinalizeCollapseAnim;
    function  GetImages: TImageList;
    procedure RecalcHeaderLayout;
    procedure SetAnimateCollapse(const AValue: Boolean);
    procedure SetExpandGlyphKind(AValue: TExpandGlyphKind);
    procedure SetExpandGlyphSize(AValue: Integer);
    procedure SetExpandGlyphGap(AValue: Integer);
    procedure SetExpandGlyphMargin(AValue: Integer);
    procedure SetImages(AValue: TImageList);
    procedure SetMultiSelect(AValue: Boolean);
    procedure SetRootNodes(AValue: TTreeNodes);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetShowCheckBoxes(AValue: Boolean);
    procedure SetShowExpandCollapse(AValue: Boolean);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetShowSearch(AValue: Boolean);
    procedure SetScrollBarOverlay(AValue: Boolean);
    procedure SetShowStatusBar(AValue: Boolean);
    procedure SetShowTreeLines(AValue: Boolean);
    /// <summary><see cref="ToggleNodeExpand"/> 가 준비한 자식 블록(<see cref="FAnimBlockTop"/>/
    ///   <see cref="FAnimBlockH"/>)을 대상으로 reveal 애니메이션을 시작한다. 자식 블록 높이가 0이면
    ///   애니메이션 없이 즉시 확정한다. 진행 중이던 애니가 있으면 먼저 안전하게 정지(콜백 없음)한
    ///   뒤 새로 시작한다.</summary>
    /// <param name="ANode">애니메이션 대상 노드.</param>
    /// <param name="AIndex"><see cref="GetDisplayNodes"/> 상의 <paramref name="ANode"/> 행 인덱스.</param>
    /// <param name="AExpanding">True=펼침(progress 0→1), False=접힘(progress 1→0).</param>
    procedure StartCollapseAnim(ANode: TTreeNode; AIndex: Integer; AExpanding: Boolean);
    /// <summary>진행 중인 reveal 애니가 있으면 콜백 없이 안전하게 정지한다. 외부 트리거(필터·DPI
    ///   변경·Clear 등)로 <see cref="FAnimNode"/> 가 가리키던 노드/배치가 무효화될 수 있는 지점마다
    ///   호출해 애니 중 dangling 참조·어긋난 좌표를 방지한다.</summary>
    procedure StopAnimIfActive;
    /// <summary>노드의 펼침/접힘 상태를 토글한다. <see cref="CanAnimateCollapse"/> 이면 자식 블록
    ///   reveal 애니메이션(<see cref="StartCollapseAnim"/>)으로, 아니면 즉시 BuildFlatList 로 전환한다.
    ///   펼침은 <see cref="TTreeNode.Expanded"/> 를 즉시 True 로 반영(+<see cref="DoNodeExpand"/> 즉시
    ///   발생), 접힘은 애니 완료(OnDone) 시점에 False 로 확정한다.</summary>
    /// <param name="ANode">토글할 노드(<see cref="IsExpandable"/>=True).</param>
    /// <param name="AIndex"><see cref="GetDisplayNodes"/> 상의 <paramref name="ANode"/> 행 인덱스(호출
    ///   시점 기준 — 토글 전 노드보다 앞선 행은 바뀌지 않으므로 펼침 BuildFlatList 이후에도 유효하다).</param>
    procedure ToggleNodeExpand(ANode: TTreeNode; AIndex: Integer);
    /// <summary>애니 진행 중(<see cref="FAnimNode"/>&lt;&gt;nil) 콘텐츠 전체 높이를 현재
    ///   <see cref="FAnimProgress"/> 로 트윈해 <see cref="TScrollControl.SetContentSize"/> 에
    ///   반영한다 — 스크롤바가 자식 블록이 드러나는 만큼만 늘어나도록 맞춘다.</summary>
    procedure UpdateAnimContentSize;
    procedure WMChar(var AMessage: TWMChar); message WM_CHAR;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    function ColorGoesOverStyle: Boolean; override;
    function IsDefaultColor(AValue: TColor): Boolean; override;
    function  DrawsLiteralText: Boolean; override;
    function EffectiveHeaderHeight: Integer;
    /// <summary>바닥 상태 표시줄이 실제로 차지하는 높이. 꺼져 있으면 0.</summary>
    /// <remarks>
    ///   주의: <b>배치·그리기는 <see cref="StatusHeight"/> 를 직접 읽지 않는다.</b> 그 값은
    ///   「켰을 때의 높이」이고, 실제로 자리를 주는지는 <see cref="ShowStatusBar"/> 가 정한다.
    ///   한 곳이라도 필드를 직접 읽으면 꺼 둔 트리에서 <b>내용 영역과 그림이 어긋난다</b>.
    /// </remarks>
    function EffectiveStatusHeight: Integer;
    /// <summary>확장/축소 토글 한 변(96DPI 논리 px). <see cref="ExpandGlyphSize"/> 가 0 이면 기본값
    ///   <c>TV_TOGGLE_SIZE</c> 를 돌려준다 — 렌더와 배치가 같은 값을 쓰도록 이 하나만 본다.</summary>
    function EffectiveExpandGlyphSize: Integer;
    /// <summary>실제로 쓸 토글~아이콘 간격. <c>ExpandGlyphGap</c> 이 0 이면 <c>TV_TOGGLE_GAP</c>.</summary>
    function EffectiveExpandGlyphGap: Integer;
    function EffectiveExpandGlyphMargin: Integer;
    /// <summary>글자(아이콘)가 시작하는 왼쪽 여백 — <b>토글이 들어갈 자리를 늘 확보</b>한다(px).</summary>
    /// <remarks>주의: 그리기·히트 테스트·토글 영역이 모두 이 하나를 쓴다 — 옛 상수를 쓰는 곳이
    ///   하나라도 남으면 그린 자리와 누르는 자리가 갈린다.</remarks>
    function TextLeftPx: Integer;
    /// <summary>확장/축소 토글 글리프가 차지하는 <b>가로 범위</b>. 펼칠 수 없는 노드면 False.</summary>
    /// <param name="ANode">잴 노드.</param>
    /// <param name="ALeft">토글의 왼쪽 x(클라이언트 좌표).</param>
    /// <param name="ARight">토글의 오른쪽 x(그 다음 픽셀).</param>
    /// <returns>토글이 있는 노드면 True.</returns>
    /// <remarks>주의: <c>PaintNode</c> 와 <b>같은 식</b>으로 잰다 — 두 벌이 되면 그린 자리와 누르는
    ///   자리가 언젠가 갈린다. 가로 스크롤도 함께 반영한다.</remarks>
    function ExpandGlyphBand(ANode: TTreeNode; out ALeft, ARight: Integer): Boolean;
    procedure BuildFlatList; virtual;
    /// <summary>노드 컬렉션의 <b>구조</b>가 바뀌었을 때 표시 목록을 다시 만들고 그린다.</summary>
    /// <remarks>
    ///   주의: <c>InvalidateTree</c> 만으로는 <b>모자란다</b>. 그것은 <c>FFlatNodes</c> 를 <b>걷기만</b>
    ///   하는데, 노드가 지워졌으면 그 목록에 <b>해제된 노드 포인터</b>가 남아 있다 —
    ///   <c>UpdateContentHeight → CalcContentWidth → HasChildren</c> 이 죽은 노드를 읽는다.
    ///   <c>TTreeNode.Destroy</c> 가 <c>FreeAndNil(FChildren)</c> 로 필드를 <b>먼저 nil</b> 로
    ///   만들기 때문에, 메모리가 아직 덮이지 않았으면 <c>nil.Count</c> 가 되어
    ///   <c>TCollection.GetCount</c> 에서 AV 가 난다.
    ///   <para><c>FFilteredNodes</c> 쪽의 같은 문제는 <see cref="BuildFlatList"/> 의 주석 참조.</para>
    /// </remarks>
    function  GetTopNode: TTreeNode;
    procedure SetTopNode(AValue: TTreeNode);
    procedure RebuildFlatFromCollection;
    /// <summary><see cref="ShowTreeLines"/> 렌더에 필요한 레벨별 세로선 여부를 표시 목록 전체에 대해
    ///   미리 계산한다(<see cref="Paint"/> 가 노드 루프 앞에서 1회 호출).</summary>
    /// <remarks>
    ///   주의: 노드에는 부모 참조가 없어 "마지막 자식인가"를 Depth 나열에서 되짚어야 한다. 노드마다
    ///   뒤쪽을 훑으면 O(n²) 이므로, 뒤에서 앞으로 한 번 훑어 형제 유무를 정하고 다시 앞에서
    ///   뒤로 훑어 조상 마스크를 만든다(둘 다 O(n)). 깊이 64 이상은 마스크 밖이라 선을 접는다.
    /// </remarks>
    /// <param name="ANodes">현재 표시 목록(<see cref="GetDisplayNodes"/>).</param>
    procedure BuildTreeLineFlags(ANodes: TList<TTreeNode>);
    function CalcContentWidth(ANodes: TList<TTreeNode>): Integer; virtual;
    /// <summary>한 행 안에서 체크박스 글리프가 차지하는 사각형. <see cref="ShowCheckBoxes"/> 가
    ///   False 면 빈 사각형을 돌려준다.</summary>
    /// <remarks>주의: 렌더(<see cref="PaintNode"/>)와 히트테스트(<see cref="MouseDown"/>)가 <b>같은</b>
    ///   식을 쓰도록 한 곳에 둔다 — 두 곳에 따로 적으면 클릭 자리와 그려진 자리가 조용히 어긋난다.</remarks>
    /// <param name="ANode">대상 노드(들여쓰기 깊이를 읽는다).</param>
    /// <param name="AY">행의 상단 Y(클라이언트 좌표).</param>
    /// <param name="AH">행 높이.</param>
    function CheckBoxRect(ANode: TTreeNode; AY, AH: Integer): TRect;
    /// <summary>체크박스 + 그 뒤 간격이 차지하는 가로 폭(0 = 체크박스 없음). 렌더와 폭 계산이 공유한다.</summary>
    function CheckBoxSpace: Integer;
    /// <summary>표시 목록 <paramref name="AIndex"/> 행이 차지하는 사각형(클라이언트 좌표).</summary>
    /// <remarks>보이지 않는 행이어도 계산은 한다 — 화면 밖 좌표가 그대로 나온다.</remarks>
    function NodeRowRect(AIndex: Integer): TRect;
    /// <summary>
    ///   노드의 <b>본문 텍스트</b>가 시작하는 X(들여쓰기·체크박스·아이콘을 지난 자리).
    /// </summary>
    /// <remarks>주의: <see cref="PaintNode"/> 의 LX 계산과 <b>같은 규칙</b>이어야 한다 —
    ///   어긋나면 이름 편집기가 글자와 다른 자리에 뜬다.</remarks>
    function NodeTextLeft(ANode: TTreeNode): Integer;
    procedure ClearFilter; virtual;
    procedure DoFilterChanged; virtual;
    /// <summary>현재 <c>FilterText</c> 로 표시 목록(<c>FFilteredNodes</c>)을 다시 만든다.</summary>
    /// <remarks>
    ///   스크롤·선택은 건드리지 않는다 — 그 초기화는 <see cref="DoFilterChanged"/>(사용자가
    ///   필터 문자열을 바꾼 경우)의 몫이다.
    ///   <para>주의: <c>BuildFlatList</c> 가 이것을 반드시 불러야 한다. 안 부르면 필터본이 삭제된
    ///   노드를 계속 가리킨다.</para>
    /// </remarks>
    procedure ApplyFilter;
    /// <summary>사용자가 체크박스를 눌러 상태가 바뀐 뒤 발생 — <see cref="OnCheckClick"/> 를 낸다.
    ///   코드로 <c>Node.Checked</c> 를 바꾼 경우에는 발생하지 않는다.</summary>
    procedure DoCheckClick(ANode: TTreeNode); virtual;
    procedure DoNodeClick(ANode: TTreeNode); virtual;
    procedure DoNodeCollapse(ANode: TTreeNode); virtual;
    procedure DoNodeContextMenu(ANode: TTreeNode; AX, AY: Integer); virtual;
    procedure DoNodeDblClick(ANode: TTreeNode); virtual;
    procedure DoNodeDelete(ANode: TTreeNode); virtual;
    /// <summary>
    ///   끌어 옮기기를 <b>실행하기 직전</b>에 받아 줄지 묻는다 — <see cref="OnNodeCanDrop"/> 발화.
    /// </summary>
    /// <param name="ADragNode">끌고 있는 노드.</param>
    /// <param name="ANewParent">옮겨질 새 부모(<c>nil</c> = 루트).</param>
    /// <param name="AIndex">새 부모 안에서 놓일 자리.</param>
    /// <returns>받으면 True. 훅이 붙어 있지 않으면 <b>언제나 True</b>.</returns>
    /// <remarks>
    ///   주의: 자리 계산이 <b>끝난 뒤</b>에 불린다 — 그래서 "어디로 갈지"를 보고 판단할 수 있다.
    ///   화면에 놓인 자리(<c>ADropIndex</c>)가 아니라 <b>실제 부모·형제 인덱스</b>가 넘어온다.
    /// </remarks>
    function  DoNodeCanDrop(ADragNode, ANewParent: TTreeNode; AIndex: Integer): Boolean; virtual;
    procedure DoNodeDrop(ADragNode: TTreeNode; ADropIndex: Integer); virtual;
    procedure DoNodeExpand(ANode: TTreeNode); virtual;
    procedure DoNodeSelect(ANode: TTreeNode); virtual;
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    /// <summary>다중 선택 집합이 바뀐 뒤 발생 — <see cref="OnSelectionChange"/> 를 낸다.</summary>
    procedure DoSelectionChange; virtual;
    function GetDisplayNodes: TList<TTreeNode>;
    function GetNodeAt(AY: Integer): Integer;
    function GetNodeHasChildren(ANode: TTreeNode): Boolean; virtual;
    function GetNodeHeight(ANode: TTreeNode): Integer; virtual;
    function GetSelectedNode: TTreeNode;
    procedure InvalidateTree; virtual;
    function IsExpandable(ANode: TTreeNode): Boolean; virtual;
    /// <summary>표시 목록의 한 행이 선택 상태로 그려져야 하는지.</summary>
    /// <remarks>주의: 모드마다 진실원본이 하나다 — <see cref="MultiSelect"/>=False 면
    ///   <see cref="SelectedIndex"/>, True 면 <see cref="TTreeNode.Selected"/>. 둘을 섞어 읽으면
    ///   모드를 오갈 때 화면과 API 가 어긋난다.</remarks>
    function IsIndexSelected(AIndex: Integer): Boolean; virtual;
    function MatchesFilter(ANode: TTreeNode; const AFilter: string): Boolean; virtual;
    function NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap; virtual;
    /// <summary>이 노드의 글자색 — 기본은 테마가 정한 본문 색이다.</summary>
    /// <param name="ANode">그릴 노드.</param>
    /// <param name="ASelected">지금 선택된 줄인가.</param>
    /// <param name="AHover">마우스가 얹혀 있는 줄인가.</param>
    /// <returns>글자·잎 아이콘·포커스 테두리에 쓸 색.</returns>
    /// <remarks>주의: <b>줄마다 색을 달리하려면 이것을 재정의한다</b> — 그러지 않으면 파생은 색을
    ///   바꿀 길이 없어 <see cref="PaintNode"/> 를 통째로 다시 적게 된다(아이콘·토글·선택 배경까지
    ///   베껴야 한다). 예: 파일 트리가 다루지 못하는 확장자를 흐리게 그린다.
    ///   <para>주의: 핫패스다(노드마다 한 번) — 무거운 계산을 넣지 말고, 필요하면 결과를 캐시한다.</para></remarks>
    function NodeTextColor(ANode: TTreeNode; ASelected, AHover: Boolean): TColor; virtual;
    /// <summary>이름 편집이 <b>끝났다</b> — 확정이든 취소든 한 번 불린다.</summary>
    /// <param name="ANode">고치고 있던 노드.</param>
    /// <param name="AAccepted">확정(<c>Enter</c>·포커스 이동)이면 True, 취소(<c>Esc</c>)면 False.</param>
    /// <remarks>주의: <b><see cref="OnNodeEdited"/> 로는 알 수 없는 끝</b>이 둘 있다 — <c>Esc</c> 로
    ///   취소했을 때와, 확정했지만 <b>글자가 그대로</b>일 때. 새로 만드는 항목을 임시 노드로
    ///   끼워 넣는 쪽에서는 그 둘이 「치우라」는 뜻이라, 이것이 없으면 만들다 만 빈 줄이 남는다.
    ///   <para>주의: <c>OnNodeEdited</c> 보다 <b>뒤에</b> 불린다 — 확정된 글자를 먼저 받아 두고
    ///   여기서 마무리하면 된다.</para></remarks>
    procedure DoNodeEditEnd(ANode: TTreeNode; AAccepted: Boolean); virtual;
    /// <summary>줄 오른쪽 배지 자리의 폭(디바이스 픽셀). 0 이면 배지를 그리지 않는다.</summary>
    /// <param name="AD2D">글자 폭을 잴 캔버스.</param>
    /// <param name="ANode">그릴 노드.</param>
    /// <returns>기본은 <see cref="TTreeNode.Badge"/> 글자를 담는 동그란 배지의 폭.</returns>
    /// <remarks>주의: 배지 대신 아이콘 줄 같은 것을 그리려면 이것과 <see cref="PaintNodeBadge"/> 를 함께
    ///   재정의한다. 글자는 이 폭 앞에서 말줄임되므로 둘이 겹치지 않는다(<c>PaintNode</c> 를 통째로
    ///   다시 적으면 선택 배경·토글·아이콘까지 베껴야 한다). 핫패스다.</remarks>
    function  NodeBadgeWidth(AD2D: TD2DCanvas; ANode: TTreeNode): Integer; virtual;
    /// <summary>배지 자리를 그린다 — <see cref="NodeBadgeWidth"/> 가 0 보다 클 때만 불린다.</summary>
    /// <param name="ARect">배지 자리(줄의 세로 가운데, 오른쪽 끝에 붙은 사각형).</param>
    /// <param name="ATextColor">이 줄의 글자색.</param>
    procedure PaintNodeBadge(AD2D: TD2DCanvas; ANode: TTreeNode; const ARect: TRect; ATextColor: TColor); virtual;
    procedure PaintHeader(AD2D: TD2DCanvas; const ARect: TRect); virtual;
    procedure PaintNode(AD2D: TD2DCanvas; ANode: TTreeNode; AIndex, AY, AH: Integer; ASelected, AHover: Boolean); virtual;
    /// <summary>한 노드의 트리 연결선(조상 세로선 + 자기 자리의 ├/└ 와 가로선)을 그린다.
    ///   <see cref="ShowTreeLines"/> 가 False 면 아무것도 그리지 않는다.</summary>
    /// <remarks>PaintNode 와 나눠 둔 이유는 파생이 PaintNode 를 override 해도 선을 그대로 쓸 수
    ///   있게 하기 위함이다.</remarks>
    /// <param name="AIndex">표시 목록 상의 행 인덱스(<see cref="BuildTreeLineFlags"/> 결과의 키).</param>
    /// <param name="ALX">이 노드의 아이콘/텍스트 시작 X(가로 스크롤 반영 후).</param>
    /// <param name="AColor">선 색(본문 텍스트색과 같은 색을 옅게 쓴다).</param>
    procedure PaintNodeLines(AD2D: TD2DCanvas; ANode: TTreeNode; AIndex, AY, AH, ALX: Integer;
      AColor: TColor); virtual;
    procedure PaintStatusBar(AD2D: TD2DCanvas; const ARect: TRect); virtual;
    function ScrollViewportRect: TRect; override;
    /// <summary>바는 늘 가장자리에 붙는다 — 뷰포트를 좁히는 것과 바를 어디에 그리는지는 별개다.</summary>
    function ScrollBarBoundsRect: TRect; override;
    /// <summary>표시 목록의 <paramref name="AFrom"/> ~ <paramref name="ATo"/> 구간(양끝 포함)을
    ///   선택으로 표시한다. 나머지 노드의 선택은 지우지 않는다(Ctrl+Shift 조합 대응).</summary>
    procedure SelectRange(AFrom, ATo: Integer);
    /// <summary>사용자 조작으로 한 노드의 체크를 뒤집는다 — 자손 전파 후
    ///   <see cref="DoCheckClick"/> 을 발생시키고 다시 그린다.</summary>
    procedure ToggleNodeCheck(ANode: TTreeNode); virtual;
    /// <summary>마우스/키보드 조작 한 번을 선택 집합에 반영한다(Ctrl=토글, Shift=범위, 없으면 단일).
    ///   <see cref="MultiSelect"/> 가 False 면 단일 선택으로 처리한다.</summary>
    /// <param name="AIndex">조작 대상 행.</param>
    /// <param name="AShift">눌린 보조키.</param>
    procedure UpdateSelectionFromInput(AIndex: Integer; AShift: TShiftState); virtual;
    procedure UpdateContentHeight; virtual;
    procedure UpdateStatusText; virtual;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DblClick; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    { 주의: <b>방향키는 <u>선택</u>을 옮긴다 — 스크롤이 아니다.</b> 이것을 재정의하지 않으면
      조상(<c>TScrollControl.KeyDown</c>)이 화살표를 <b>스크롤로 먹어</b>, 바로 위
      <c>KeyDown</c> 의 <c>VK_UP</c>·<c>VK_DOWN</c> 처리가 <b>한 번도 돌지 않는다</b> —
      항목은 그대로인데 화면만 위아래로 밀린다. }
    function  ArrowKeysMoveSelection: Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>끌던 것을 <b>없던 일로</b> 되돌린다 — 전역 커서까지 제자리로.</summary>
    /// <remarks>
    ///   주의: <c>Screen.Cursor</c> 는 <b>전역</b>이다. 끌던 도중 포커스를 잃어(Alt+Tab) 마우스를
    ///   놓는 신호를 못 받으면 <b>앱 전체의 커서가 끌기 모양으로 남는다</b> — 그때는 이 트리를
    ///   다시 만지기 전에는 풀리지 않는다.
    /// </remarks>
    procedure CancelNodeDrag;
    procedure DoExit; override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Paint; override;
    procedure Resize; override;
    procedure ThemeChanged; override;

    /// <summary>노드 펼침·접힘 전환에 자식 블록 높이 reveal 애니메이션을 사용할지 여부. 기본 True.
    ///   False 면 즉시(BuildFlatList 만으로) 전환한다.</summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write SetAnimateCollapse default True;
    /// <summary>
    ///   드래그로 노드 순서를 바꿀 수 있게 한다(기본 False).
    ///   켜면 놓는 자리의 <b>형제로</b> 재배치한다 — 부모를 바꾸려면
    ///   <see cref="MoveNode"/> 를 직접 호출한다.
    /// </summary>
    /// <remarks>
    ///   주의: 기본값이 False(opt-in)다 — 꺼져 있으면 드래그 표시만 되고 노드는 움직이지 않는다.
    /// </remarks>
    property AllowDragReorder: Boolean read FAllowDragReorder write FAllowDragReorder default False;
    { 베이스(TScrollControl)가 들고 있는 빈 목록 안내를 디자이너에 노출한다.
      주의: 빈 트리도 목록·표와 똑같이 "고장난 것처럼" 보인다. }
    property EmptyText;
    /// <summary>
    ///   <b>F2</b> 로 노드 이름을 그 자리에서 고칠 수 있게 한다(기본 False).
    /// </summary>
    /// <remarks>
    ///   Enter 로 확정, Esc 로 취소, 포커스가 떠나면 확정한다. 확정되면
    ///   <see cref="OnNodeEdited"/> 가 발생한다.
    ///   <para>주의: 편집 중에 트리가 다시 만들어지면(필터·펼침·<c>Clear</c>) 편집은 <b>취소</b>된다 —
    ///   그 노드가 화면에서 사라졌는데 편집기만 떠 있으면 엉뚱한 자리에 글자를 쓰게 된다.</para>
    /// </remarks>
    property AllowNodeEdit: Boolean read FAllowNodeEdit write FAllowNodeEdit default False;
    property DragNode: TTreeNode read FDragNode;
    property DropTargetIndex: Integer read FDropTargetIndex;
    /// <summary>
    ///   끌어 옮기기를 <b>실행하기 전에</b> 발생한다 — <c>AAllow := False</c> 로 거부할 수 있다.
    /// </summary>
    /// <remarks>
    ///   <para>지정하지 않으면 <b>언제나 받는다</b>. 자리 계산이 끝난 뒤에
    ///   불리므로 새 부모(<c>nil</c>=루트)와 형제 인덱스를 보고 판단할 수 있다.</para>
    ///   <para>주의: <b>여기서 막고, 옮긴 뒤 되돌리지 마십시오</b> — 사후 검사로 트리를 다시
    ///   만들면 <b>한 프레임 동안 잘못된 배치가 보인다</b>. 이 훅은 그 깜빡임을 없애려고
    ///   낸 것이다.</para>
    ///   <para>거부하면 <see cref="OnNodeMoved"/> 도 발생하지 않는다 — 아무 일도 없었던 것과 같다.</para>
    /// </remarks>
    property OnNodeCanDrop: TTreeNodeCanDropEvent read FOnNodeCanDrop write FOnNodeCanDrop;
    /// <summary>드래그로 노드가 실제로 옮겨진 뒤 발생한다.</summary>
    property OnNodeMoved: TTreeNodeEvent read FOnNodeMoved write FOnNodeMoved;
    procedure SetFilterText(const AValue: string);
    property FilterText: string read FFilterText write SetFilterText;
    property FilteredNodes: TList<TTreeNode> read FFilteredNodes;
    property FlatNodes: TList<TTreeNode> read FFlatNodes;

    { IPrintable — 펼쳐진 노드를 들여쓴 목록으로 인쇄한다. }
    /// <summary>
    ///   주어진 지면에 맞춰 인쇄 배치를 계산하고 총 페이지 수를 돌려줍니다(<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">지면 정보.</param>
    /// <returns>총 페이지 수. 펼쳐진 노드가 없으면 0.</returns>
    /// <remarks>주의: <b>화면에 펼쳐진 것만</b> 인쇄합니다 — 접힌 가지는 나오지 않습니다.
    ///   전부 인쇄하려면 <c>ExpandAll</c> 을 먼저 부르십시오.</remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>계산된 배치로 한 페이지를 캔버스에 그립니다(<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">그릴 캔버스.</param>
    /// <param name="APage">그릴 페이지 정보.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
    /// <summary>아이콘을 따로 주지 않은 <b>잎 노드</b>에 그릴 기본 아이콘의 이름(기본 <c>'file'</c>).</summary>
    /// <remarks>
    ///   주의: <b>빈 문자열이면 아무것도 그리지 않는다</b> — 아이콘 자리도 함께 사라져 글자가
    ///   왼쪽으로 붙는다(자리만 비우는 것이 아니다).
    ///   <para>파일 목록이 아닌 트리 — 문서 목차·분류 트리처럼 <b>항목이 파일이 아닌</b>
    ///   곳에서 쓴다. 그런 자리에서 문서 아이콘은 뜻이 없는데도 눈이 먼저 그것을 읽는다.</para>
    ///   <para>비트맵(<see cref="NodeIconBitmap"/>)·<c>Images</c>/<c>ImageIndex</c>·
    ///   <c>IconName</c> 이 있으면 그쪽이 이깁니다 — 이 값은 <b>아무것도 없을 때</b>만 쓰입니다.</para>
    /// </remarks>
    property DefaultLeafIcon: string read FDefaultLeafIcon write SetDefaultLeafIcon stored IsDefaultLeafIconStored;
    property HeaderHeight: Integer read FHeaderHeight write FHeaderHeight stored IsHeaderHeightStored;
    property HoverIndex: Integer read FHoverIndex;
    property IsDragging: Boolean read FIsDragging;
    property NodeIndent: Integer read FNodeIndent write SetNodeIndent stored IsNodeIndentStored;
    /// <summary>노드 한 줄의 높이(96DPI 논리값). <c>0</c> 이면 기본값(22)을 쓴다.</summary>
    /// <remarks>
    ///   주의: <b>줄 높이는 아이콘 크기와 함께 정해진다.</b> 기본 22 는 16px 글리프에 맞춘
    ///   값이라, 아이콘을 키우거나 손가락으로 누를 목록에서는 좁다.
    ///   주의: <c>0</c> 을 「기본」으로 둔다 — 22 를 박아 두면 나중에 기본값을 고쳐도
    ///   <b>이미 저장된 폼은 옛 값을 그대로</b> 들고 있게 된다.
    ///   주의: <b>모든 노드가 같은 높이</b>다. 노드마다 다른 높이는 두지 않았다 —
    ///   자리 계산(<c>GetNodeHeight</c>)이 여러 곳에서 누적되므로 한 곳이라도 다른 규칙을
    ///   쓰면 맞히기와 그리기가 어긋난다.
    /// </remarks>
    property NodeHeight: Integer read FNodeHeight write SetNodeHeight default 0;
    /// <summary>
    ///   펼치기/접기 토글의 모양. 기본 <c>egkRoundRectSign</c>(모서리가 둥근 사각 안에
    ///   [+]/[−] — 전통적 트리 스타일)이다. <c>egkCircleChevron</c> 을 주면 다른 컨트롤(Vcl.NavView/
    ///   Vcl.TreeList 등)과 같은 원형 chevron 으로, <c>egkDefault</c> 를 주면 전역 설정
    ///   (<see cref="TGlyphs.DefaultExpandGlyph"/>)을 따른다.
    /// </summary>
    /// <remarks>
    ///   주의: 렌더는 <see cref="TGlyphs.DrawExpand"/>(글리프 SSOT)에 그대로 위임한다 — 새
    ///   드로잉 코드를 만들지 않는다. 다른 컨트롤은 여전히 <c>DrawExpandToggle</c>
    ///   래퍼(egkDefault 고정)를 쓰므로 이 기본값 변경은 <b>Vcl.TreeView 에만</b> 적용되고
    ///   Vcl.NavView/Vcl.TreeList/Vcl.ContentPanel 에는 번지지 않는다.
    /// </remarks>
    property ExpandGlyphKind: TExpandGlyphKind read FExpandGlyphKind write SetExpandGlyphKind default egkRoundRectSign;
    /// <summary>
    ///   오른쪽 단추 메뉴에 「펼치기/접기」·「모두 펼치기」·「모두 접기」를 넣는다. 기본 True.
    /// </summary>
    /// <remarks>
    ///   <c>PopupMenu</c> 가 없으면 이 항목들만으로 메뉴가 뜨고, <c>PopupMenu</c>(<c>TPopupMenu</c>)가 있으면 그 메뉴의
    ///   끝에 구분선과 함께 덧붙는다 — 앱의 항목이 먼저, 트리의 항목이 뒤. 자식을 가진 노드가 하나도 없으면
    ///   넣지 않는다. <c>OnContextPopup</c> 에서 <c>Handled</c> 를 True 로 하면 아무것도 뜨지 않는다.
    ///   <c>PopupMenu</c> 가 없을 때, 부모 쪽(패널·폼)에 <c>PopupMenu</c> 나 <c>OnContextPopup</c> 이 있으면 그쪽에 맡긴다.
    /// </remarks>
    property ExpandMenu: Boolean read FExpandMenu write FExpandMenu default True;
    /// <summary>
    ///   펼치기/접기 토글 한 변의 크기(96DPI 논리 px). 0(기본)이면 컨트롤 기본값을 씁니다.
    ///   현재 DPI 배율은 렌더 시점에 자동으로 적용되므로 여기에는 96DPI 기준값을 넣습니다.
    /// </summary>
    /// <remarks>
    ///   행 높이(<c>NodeHeight</c>)보다 크게 잡으면 위아래가 잘려 보입니다 — 기본 행 높이 22 에는
    ///   12 안팎이 알맞습니다.
    /// </remarks>
    property ExpandGlyphSize: Integer read FExpandGlyphSize write SetExpandGlyphSize default 0;
    /// <summary>
    ///   펼치기/접기 토글의 오른쪽 끝과 아이콘·텍스트 시작 사이의 간격(96DPI 논리 px).
    ///   0(기본)이면 컨트롤 기본값(<c>TV_TOGGLE_GAP</c> = 6)을 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 기본값 2 는 <b>둘레가 있는 토글</b>(원·사각)을 전제로 한 값입니다. 둘레 없는
    ///   <c>egkChevron</c> 처럼 글리프만 그리면 아이콘에 바짝 붙어 보이므로 8 안팎을 줍니다
    ///   (윈도우 탐색기가 그 정도입니다).
    ///   <para>주의: 선택 배경의 왼쪽 경계도 이 값을 따라갑니다 — 토글을 침범하지 않게 잘리므로,
    ///   넓히면 강조 막대도 그만큼 왼쪽으로 넓어집니다.</para>
    /// </remarks>
    property ExpandGlyphGap: Integer read FExpandGlyphGap write SetExpandGlyphGap default 0;
    /// <summary>
    ///   최상위 노드의 펼치기/접기 토글 왼쪽에 남기는 여백(96DPI 논리 px).
    ///   0(기본)이면 컨트롤 기본값(<c>TV_TOGGLE_MARGIN</c> = 6)을 씁니다.
    /// </summary>
    property ExpandGlyphMargin: Integer read FExpandGlyphMargin write SetExpandGlyphMargin default 0;
    /// <summary>
    ///   노드의 <b>아무 자리나</b> 눌러도 펼침이 뒤집히는가. 기본 True.
    /// </summary>
    /// <remarks>
    ///   주의: <b>끄면 토글 글리프에서만</b> 접히고, 글리프를 누른 클릭은 <b>선택을 옮기지
    ///   않는다</b> — 접기와 이동이 온전히 갈린다.
    ///   <para>주의: <b>노드를 누르는 것이 곧 명령인 트리에서 꺼야 한다.</b> 목차처럼 한 번
    ///   눌러 그 자리로 뛰는 트리에서는, 자식이 있는 항목을 누를 때마다 <b>이동과 접기가
    ///   함께</b> 일어나 글이 눈앞에서 접힌다.</para>
    ///   <para>주의: 기본이 True 인 까닭: 파일 트리처럼 <b>펼치는 것 자체가 목적</b>인 트리에서는
    ///   행 아무 데나 눌러 펼치는 편이 빠르다.</para>
    /// </remarks>
    property ToggleOnNodeClick: Boolean read FToggleOnNodeClick write FToggleOnNodeClick default True;
    /// <summary>
    ///   펼칠 수 있는 노드의 <b>아이콘</b>을 누르면 펼침이 뒤집히는가. 토글 글리프 없이
    ///   (<c>ExpandGlyphKind = egkNone</c>) 아이콘이 그 몫을 하는 목록에 쓴다 - 델파이 프로젝트
    ///   관리자처럼 노드마다 종류 아이콘을 달고 [+]/[-] 를 그리지 않는 경우.
    /// </summary>
    property IconTogglesExpand: Boolean read FIconTogglesExpand write FIconTogglesExpand default False;
    /// <summary>
    ///   접기/펼치기 토글을 <b>본문 색</b>으로 그린다. 기본 False(다른 장식과 같은 흐린 색).
    /// </summary>
    /// <remarks>
    ///   주의: <b>둘레 없는 꺾쇠(<c>egkChevron</c>)에서 켜라.</b> 토글은 기본적으로 트리 선·잎
    ///   아이콘과 같은 <c>text.secondary</c> 로 그려지는데, 둘레가 사라지면 그 색이 너무
    ///   조용해 <b>접을 수 있다는 것 자체가 눈에 띄지 않는다</b>.
    ///   <para>주의: 색을 값으로 받지 않고 <b>참거짓</b>으로 둔 까닭: 색을 받아 두면 테마를 바꿀 때
    ///   그 값만 옛 테마에 남는다. 켜고 끄기만 하면 <c>Paint</c> 가 그때의 테마에서 본문 색을
    ///   다시 읽는다.</para>
    /// </remarks>
    property ExpandGlyphStrong: Boolean read FExpandGlyphStrong write FExpandGlyphStrong default False;
    /// <summary>
    ///   Ctrl+클릭·Shift+클릭·Shift+방향키로 <b>여러 노드</b>를 고를 수 있게 한다. 기본 False.
    /// </summary>
    /// <remarks>
    ///   켜면 선택 집합의 진실원본이 <see cref="TTreeNode.Selected"/> 로 옮겨간다 —
    ///   펼침·접힘·필터로 표시 목록이 다시 만들어져도 선택이 <b>노드를 따라간다</b>.
    ///   (행 번호로 들고 있으면 노드를 펼치는 순간 엉뚱한 행이 선택된 것처럼 보인다.)
    ///   <para>끄면 그때까지의 다중 선택은 <see cref="SelectedIndex"/> 하나로 접힌다.</para>
    ///   <para>주의: 체크박스와는 무관하다 — <see cref="ShowCheckBoxes"/> 는 따로 켠다.</para>
    /// </remarks>
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    property RootNodes: TTreeNodes read FRootNodes write SetRootNodes stored IsRootNodesStored;
    /// <summary>
    ///   현재 <b>포커스</b>(커서) 행. 다중 선택에서도 방향키가 움직이는 그 행 하나를 가리킨다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="MultiSelect"/> 가 True 면 이것만으로 선택 집합을 알 수 없다 —
    ///   <see cref="SelectedNodes"/> 를 쓴다.
    ///   <para>주의: <b>세우면 <u>보이는 데까지 끌어오고 다시 그린다</u>.</b> 쓰는
    ///   쪽마다 <c>EnsureVisible</c> 과 다시 그리기를 손수 부르게 하면 언젠가 잊힌다.</para>
    ///   <para>주의: <b>선택 이벤트는 쏘지 않는다</b> — 코드가 고른 것과 사용자가 고른 것을 섞으면
    ///   목록을 눌러 본문을 옮기고 본문이 다시 목록을 맞추는 자리에서 <b>되먹임</b>이 생긴다.</para>
    /// </remarks>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default -1;
    /// <summary>
    ///   각 노드 앞에 체크박스를 그린다. 기본 False.
    /// </summary>
    /// <remarks>
    ///   체크는 선택과 <b>완전히 독립</b>이다 — 체크박스 자리를 누르면 체크만 뒤집히고 선택 행은
    ///   그대로다. 상태는 <see cref="TTreeNode.Checked"/> 에 있고 부모↔자식이 연동된다
    ///   (<see cref="TTreeNode.CheckState"/> 로 부분 체크가 표시된다).
    ///   <para>켜면 Space 키가 필터 입력이 아니라 <b>체크 토글</b>로 쓰인다.</para>
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;
    /// <summary>폭이 모자라 말줄임으로 잘린 노드에 머물면 <b>전체 글자</b>를 툴팁으로 보입니다. 기본 True.</summary>
    /// <remarks>
    ///   주의: 다 보이는 노드에는 띄우지 않는다 — 읽히는 글자를 툴팁으로 한 번 더 보이면 잡음이다.
    ///   노드에 <see cref="TTreeNode.Hint"/> 가 있으면 그것이 이긴다. 툴팁이 뜨려면 <c>ShowHint</c> 가 유효해야 한다.
    /// </remarks>
    property ShowTruncatedHints: Boolean read FShowTruncatedHints write FShowTruncatedHints default True;
    property ShowExpandCollapse: Boolean read FShowExpandCollapse write SetShowExpandCollapse default True;
    /// <summary>검색 박스·모두펼치기 버튼이 있는 헤더를 표시할지. 기본 False.</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default False;
    property ShowSearch: Boolean read FShowSearch write SetShowSearch default False;
    /// <summary>바닥에 상태 표시줄(<see cref="StatusText"/> 를 그리는 띠)을 둘지. 기본 False.</summary>
    /// <remarks>
    ///   주의: <b>기본이 False 인 까닭 — 켜 두면 쓰지 않는 앱에서 글자 없는 회색 띠가 남는다.</b>
    ///   <para>주의: <c>StatusText</c> 를 넣는다고 저절로 켜지지 않는다 — 자리를 차지할지 말지는
    ///   레이아웃 결정이므로 <b>여기 한 곳</b>에서만 정한다. 띠를 쓰려면 이것을 켜고
    ///   <see cref="StatusHeight"/> 로 높이를 준다.</para>
    /// </remarks>
    property ShowStatusBar: Boolean read FShowStatusBar write SetShowStatusBar default False;
    /// <summary>
    ///   세로 스크롤바를 노드 위에 <b>겹쳐</b> 그릴지 여부. 기본 <b>False</b>(자기 자리 확보).
    /// </summary>
    /// <remarks>
    ///   주의: <b>기본이 False 인 까닭</b>: 겹쳐 그리면 긴 노드 이름과
    ///   선택 배경이 바 <b>밑으로</b> 들어가 끝이 가려진다. False 면 바가 자기 폭만큼 자리를
    ///   차지하고 노드 영역이 그만큼 좁아진다. 넘치지 않아 바가 없을 때는 좁히지 않는다.
    ///   <para><c>TListBox.ScrollBarOverlay</c> 와 같은 이름·같은 뜻이다(그쪽 기본은 True).</para>
    ///   <para>자리를 차지하면(False) 내용이 넘치는 동안 바가 <b>늘</b> 보이고, 겹치면(True)
    ///   가리키거나 포커스가 있을 때만 보인다 — 이 값을 바꾸면 자동 숨김도 함께 바뀐다.</para>
    /// </remarks>
    property ScrollBarOverlay: Boolean read FScrollBarOverlay write SetScrollBarOverlay default False;
    /// <summary>
    ///   계층을 잇는 연결선(조상 세로선 + 노드로 갈라지는 가로선)을 그릴지. 기본 False.
    /// </summary>
    /// <remarks>
    ///   <see cref="TTreeList.ShowTreeLines"/> 와 이름·기본값이 같지만 모양은 다릅니다 —
    ///   이쪽은 전통적인 ├/└ 가지까지 그립니다.
    /// </remarks>
    property ShowTreeLines: Boolean read FShowTreeLines write SetShowTreeLines default False;
    /// <summary>상태 표시줄을 <b>켰을 때</b>의 높이(96DPI 논리 px 기준으로 잡아 DPI 로 올린다).</summary>
    /// <remarks>주의: 이 값이 0 이 아니어도 <see cref="ShowStatusBar"/> 가 False 면 자리를 주지 않는다.</remarks>
    property StatusHeight: Integer read FStatusHeight write SetStatusHeight stored IsStatusHeightStored;
    /// <summary>상태 표시줄에 그릴 글자. <see cref="ShowStatusBar"/> 가 켜져 있을 때만 보인다.</summary>
    property StatusText: string read FStatusText write SetStatusText;

    /// <summary>사용자가 체크박스를 눌러 상태가 바뀌었을 때 발생(대상 노드가 인자).
    ///   코드로 <c>Checked</c> 를 바꾼 경우에는 발생하지 않는다.</summary>
    property OnCheckClick: TTreeNodeEvent read FOnCheckClick write FOnCheckClick;
    property OnNodeContextMenu: TTreeNodeContextMenuEvent read FOnNodeContextMenu write FOnNodeContextMenu;
    property OnNodeDblClick: TTreeNodeEvent read FOnNodeDblClick write FOnNodeDblClick;
    { a node dragged out of the tree (past the system's drag distance with the left button down, when the tree does
      not reorder its nodes): the handler runs the drag - OLE's, to other programs - and the tree lets the press go }
    property OnNodeDragOut: TTreeNodeEvent read FOnNodeDragOut write FOnNodeDragOut;
    /// <summary>[platform] 노드가 펼쳐질 때(마우스·키보드·코드의 펼침 명령) — 자식을 그때 채우는 지연 로딩용.
    ///   여기서 바꾼 자식은 곧바로 표시 목록에 들어간다(호출 뒤 BuildFlatList).</summary>
    property OnNodeExpand: TTreeNodeEvent read FOnNodeExpand write FOnNodeExpand;
    /// <summary>노드에서 Delete 키를 눌렀을 때 발생(선택 노드가 인자).</summary>
    property OnNodeDelete: TTreeNodeEvent read FOnNodeDelete write FOnNodeDelete;
    /// <summary>노드 이름이 인플레이스 편집으로 <b>실제로 바뀐 뒤</b> 발생(취소·무변경이면 발생하지 않음).</summary>
    property OnNodeEdited: TTreeNodeEvent read FOnNodeEdited write FOnNodeEdited;
    /// <summary>사용자 조작(마우스/키보드)으로 선택 노드가 바뀌었을 때 발생(새 선택 노드가 인자, nil 가능).</summary>
    property OnNodeSelected: TTreeNodeEvent read FOnNodeSelected write FOnNodeSelected;
    property OnSearch: TTreeSearchEvent read FOnSearch write FOnSearch;
    /// <summary>다중 선택 집합이 사용자 조작으로 바뀌었을 때 발생.
    ///   <see cref="MultiSelect"/> 가 False 면 발생하지 않는다(그때는 <see cref="OnNodeSelected"/>).</summary>
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;

    // IAccessibleControl — UIA 계층 트리(FragmentRoot + 노드 프래그먼트) 노출. base 로 리프트하여
    // TShellTreeView 등 파생 컨트롤도 별도 구현 없이 트리(urTree)로 노출된다(파생은 필요 시 override).
    // 가시(펼쳐진 조상) 노드를 플랫 스냅샷으로 내보내되 Level/ParentId 로 계층을 표현한다.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;
  public
    { the nodes' text drawn by the owner (coloured code); the rest stays the tree's }
    property OnDrawNodeText: TTreeNodeDrawTextEvent read FOnDrawNodeText write FOnDrawNodeText;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>고치던 노드의 글을 확정한다(명령이 돌기 전). <see cref="Vcl.Base.Controls.TControl.FinishEdit"/> 참조.</summary>
    function  FinishEdit: Boolean; override;

    /// <summary>그 <b>표시 순번</b>의 노드가 화면에 보이도록 스크롤한다. 이미 보이면 아무 일도 하지 않는다.</summary>
    /// <param name="AIndex">평탄화된 표시 목록에서의 번호(<see cref="SelectedIndex"/> 와 같은 셈).</param>
    /// <remarks>주의: <b>public 이다</b> — 선택을 <b>코드로</b> 옮기는 소비자는 그
    ///   항목까지 스크롤할 길이 있어야 한다. <see cref="SelectedIndex"/> 는 세터가 없어
    ///   (필드 직접) 스스로 스크롤하지 않으므로, 이것이 없으면 강조만 옮기고 <b>화면 밖에
    ///   그대로 두는</b> 반쪽 동작밖에 못 만든다.</remarks>
    procedure EnsureVisible(AIndex: Integer);

    /// <summary>루트 노드를 추가한다(트리 최상위). 표시 갱신은 <see cref="BuildFlatList"/>/<see cref="ExpandAll"/> 로 이뤄진다.</summary>
    /// <param name="AText">노드 텍스트.</param>
    /// <param name="ASubText">보조 텍스트(선택).</param>
    /// <returns>추가된 노드.</returns>
    function  AddNode(const AText: string; const ASubText: string = ''): TTreeNode;
    /// <summary>트리 전체의 체크를 켜거나 끕니다.</summary>
    /// <param name="AValue">True=모두 체크, False=모두 해제.</param>
    /// <remarks><see cref="OnCheckClick"/> 는 발생하지 않습니다(사용자 조작이 아니므로).</remarks>
    procedure CheckAll(AValue: Boolean);
    /// <summary>
    ///   체크된 노드를 표시 순서대로 돌려줍니다.
    /// </summary>
    /// <returns>체크된 노드 배열. 하나도 없으면 빈 배열.</returns>
    /// <remarks>
    ///   주의: 부분 체크(<c>cgsIndeterminate</c>)인 부모는 <b>들어가지 않습니다</b>. 자식이 전부
    ///   체크된 부모는 자기 자신도 체크로 치므로 부모와 자식이 함께 들어갑니다 — 잎만 필요하면
    ///   <c>HasChildren</c> 으로 거르십시오.
    ///   <para>펼쳐지지 않아 화면에 없는 노드도 포함합니다(체크는 표시 여부와 무관).</para>
    /// </remarks>
    function  CheckedNodes: TArray<TTreeNode>;
    /// <summary>모든 노드를 제거하고 선택·호버·필터 상태를 초기화한다.</summary>
    procedure Clear;
    /// <summary>다중 선택을 모두 해제합니다(포커스 행은 그대로 둡니다).</summary>
    procedure ClearSelection;
    /// <summary>
    ///   노드 이름을 그 자리에서 고치기 시작합니다(F2 가 부르는 것과 같은 경로).
    /// </summary>
    /// <param name="ANode">고칠 노드. nil 이거나 지금 화면 목록에 없으면 아무 동작도 하지 않습니다.</param>
    /// <remarks><see cref="AllowNodeEdit"/> 가 False 면 아무 동작도 하지 않습니다.</remarks>
    procedure BeginNodeEdit(ANode: TTreeNode);
    { TVM_EDITLABEL, when no message method of a derived class took it. There is no HTREEITEM here: LParam is the node
      itself, LPARAM(Node), and one that is not shown in the tree is refused. Result: the editor's Handle, 0 when the
      name is not edited (AllowNodeEdit). Win32's other TVM_ messages are not answered }
    function StandsFor: TCommonControlKind; override;
    procedure DefaultHandler(var AMessage); override;
    /// <summary>
    ///   진행 중인 이름 편집을 끝냅니다. 편집 중이 아니면 아무 동작도 하지 않습니다.
    /// </summary>
    /// <param name="AAccept">True 면 편집한 이름을 노드에 반영합니다.</param>
    procedure EndNodeEdit(AAccept: Boolean);
    /// <summary>지금 노드 이름을 <b>그 자리에서 고치는 중</b>인가.</summary>
    /// <remarks>
    ///   주의: 키 처리에서 필요하다 — 편집 중에는 Delete·Insert·F2 가 <b>트리 명령이 아니라
    ///   글자 입력</b>이어야 한다. 이것을 묻지 않으면 이름을 고치다 Delete 를 눌렀을 때
    ///   글자가 아니라 <b>노드가 지워진다</b>.
    /// </remarks>
    function  IsEditing: Boolean;
    /// <summary>
    ///   지금 <b>끌어서 노드 순서를 바꿀 수 있는</b> 상태인가.
    /// </summary>
    /// <remarks>
    ///   주의: <c>AllowDragReorder</c> 가 꺼져 있어도 <b>끌기 시각 효과는 그대로 돌았다</b> —
    ///   삽입선까지 그려 놓고 놓으면 <c>DoNodeDrop</c> 이 즉시 나가 <b>아무 일도 일어나지
    ///   않았다</b>. 기본값이 <c>False</c> 이므로 <b>기본 상태에서 이 현상이 났다</b>.
    ///   <para>주의: <b>필터가 걸려 있어도 받지 않는다</b> — 화면이 부분집합이라 "여기 놓는다"가
    ///   전체 트리에서 어디를 뜻하는지 정할 수 없다(목록·표에서 정렬·그룹을 막은 것과
    ///   같은 이유다).</para>
    /// </remarks>
    /// <returns>끌기를 받을 수 있으면 True.</returns>
    function  CanDragReorder: Boolean;
    /// <summary>
    ///   클라이언트 좌표에 놓인 노드를 돌려줍니다. 머리글·상태표시줄·빈 자리면 <c>nil</c>.
    /// </summary>
    /// <param name="AX">클라이언트 X. 지금은 세로 위치만 보지만, 가로로 나뉜 파생을 위해 받습니다.</param>
    /// <param name="AY">클라이언트 Y.</param>
    /// <returns>그 자리의 노드. 없으면 <c>nil</c>.</returns>
    /// <remarks>
    ///   주의: <b>화면에 보이는 목록</b>(필터·접힘 반영)에서 찾습니다 — 접혀 있는 노드는 잡히지 않습니다.
    /// </remarks>
    function  NodeAtPos(AX, AY: Integer): TTreeNode;
    /// <summary>노드의 줄이 놓인 자리, 컨트롤 기준. 접힌 가지 안이라 줄이 없으면 빈 사각형(TVM_GETITEMRECT).</summary>
    function  NodeRect(ANode: TTreeNode): TRect;
    /// <summary>
    ///   글자로 노드를 찾는다. 접힌 가지 안까지 위에서부터 보고 대소문자를 가리지 않는다. 없으면 nil.
    /// </summary>
    /// <param name="AAfter">이 노드 다음부터 찾는다. nil 이면 처음부터.</param>
    /// <param name="AExact">False 면 그 글자로 시작하면 된다.</param>
    function  FindNode(const AText: string; AAfter: TTreeNode = nil; AExact: Boolean = True): TTreeNode;
    /// <summary>형제끼리 차례를 다시 세운다, 모든 가지에서. <c>ACompare</c> 가 없으면 글자 순서(TVM_SORTCHILDREN).</summary>
    procedure SortNodes(const ACompare: TTreeNodeCompare = nil);
    /// <summary>화면에 줄이 있는 노드 수 — 접힌 가지 안은 세지 않는다.</summary>
    function  RowCount: Integer;
    /// <summary>맨 위에 보이는 노드. 넣으면 그 노드가 맨 위로 오게 굴린다(TVGN_FIRSTVISIBLE).</summary>
    property TopNode: TTreeNode read GetTopNode write SetTopNode;
    /// <summary>모든 노드를 접습니다.</summary>
    procedure CollapseAll;
    /// <summary>
    ///   모든 노드를 펼칩니다.
    /// </summary>
    /// <remarks>주의: 노드가 많으면 평탄화 목록이 그만큼 커집니다 — 수천 개 규모에서는 느립니다.</remarks>
    procedure ExpandAll;
    /// <summary>보기 명령을 할 수 있는가(IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>보기 명령을 수행한다(IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>모든 노드를 펼칩니다. <see cref="ExpandAll"/> 의 다른 이름입니다.</summary>
    /// <remarks>
    ///   주의: VCL <c>TTreeView</c>·형제 <c>TTreeList</c> 가 <c>FullExpand</c> 라는 이름을
    ///   쓴다. 같은 일을 형제마다 다른 이름으로 부르면 하나를 배워도 다른 것에 못 쓴다.
    /// </remarks>
    procedure FullExpand;
    /// <summary>모든 노드를 접습니다. <see cref="CollapseAll"/> 의 다른 이름입니다.</summary>
    procedure FullCollapse;
    /// <summary>
    ///   현재 표시 중인 노드를 모두 선택합니다. <see cref="MultiSelect"/> 가 False 면 아무 일도
    ///   하지 않습니다.
    /// </summary>
    /// <remarks>주의: <b>표시 중인</b> 노드만입니다 — 접혀 있어 화면 목록에 없는 자손은 선택되지
    ///   않습니다(사용자가 Ctrl+A 로 기대하는 범위와 같게 맞춘 것).</remarks>
    procedure SelectAll;

    /// <summary>고른 노드를 클립보드에 넣습니다(계층을 들여쓰기로 표현).</summary>
    /// <remarks>
    ///   주의: <b>계층이 글자에 남는다</b> — 깊이만큼 탭을 앞에 붙인다. 목록으로 붙여 넣으면
    ///   들여쓰기가 곧 구조라 옮겨 적을 때 관계가 보존된다.
    ///   <para>고른 것이 없으면 아무 일도 하지 않는다 — 전체를 복사하면 실수로 큰 것을
    ///   붙여 넣게 된다.</para>
    /// </remarks>
    procedure CopyToClipboard;

    // IEditTarget — 트리는 읽기 전용이라 복사·전체 선택만 참을 돌려준다.
    /// <summary>항상 거짓 — 트리는 읽기 전용이다.</summary>
    function  CanCut: Boolean;
    /// <summary>표시 중인 노드 가운데 선택된 것이 하나라도 있으면 참.</summary>
    function  CanCopy: Boolean;
    /// <summary>항상 거짓 — 트리는 읽기 전용이다.</summary>
    function  CanPaste: Boolean;
    /// <summary>항상 거짓 — 트리는 읽기 전용이다.</summary>
    function  CanDelete: Boolean;
    /// <summary><c>MultiSelect</c> 이고 표시 중인 노드가 있을 때 참.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>아무 일도 하지 않는다(읽기 전용).</summary>
    procedure EditCut;
    /// <summary><see cref="CopyToClipboard"/> 를 부른다.</summary>
    procedure EditCopy;
    /// <summary>아무 일도 하지 않는다(읽기 전용).</summary>
    procedure EditPaste;
    /// <summary>아무 일도 하지 않는다(읽기 전용).</summary>
    procedure EditDelete;
    /// <summary><c>SelectAll</c> 을 부른다.</summary>
    procedure EditSelectAll;
    /// <summary>
    ///   선택된 노드를 표시 순서대로 돌려줍니다.
    /// </summary>
    /// <returns><see cref="MultiSelect"/> 가 True 면 선택 집합 전체, False 면 선택 노드 하나
    ///   (없으면 빈 배열).</returns>
    /// <remarks>주의: <b>표시 중인</b> 노드만 돌려준다 — 고른 뒤 부모를 접으면 그 노드는 결과에서
    ///   빠졌다가 다시 펼치면 선택된 채로 돌아온다(선택 자체는 노드에 남아 있다).</remarks>
    function  SelectedNodes: TArray<TTreeNode>;
    /// <summary>지정 노드를 프로그램적으로 선택하고 화면에 보이도록 스크롤한다.
    ///   <see cref="OnNodeSelected"/> 이벤트는 발생하지 않는다(외부 상태 동기화용 — 재귀 방지).</summary>
    /// <param name="ANode">선택할 노드. nil 이거나 현재 표시 목록에 없으면 아무 동작도 하지 않는다.</param>
    procedure SelectNode(ANode: TTreeNode);

    /// <summary>
    ///   트리 구조를 JSON 문자열로 직렬화한다.
    ///   각 노드는 <c>text</c>·<c>subText</c>·<c>iconName</c>·<c>imageIndex</c>·
    ///   <c>expanded</c>·<c>tag</c>·<c>children</c> 을 가진다.
    /// </summary>
    /// <returns>루트 노드 배열을 담은 JSON 문자열.</returns>
    /// <remarks>
    ///   주의: <c>Data</c>(TObject)는 직렬화하지 않는다 — 임의 객체라 표현할 방법이 없다.
    ///   식별자가 필요하면 <c>Tag</c> 를 쓴다(정수라 왕복이 보장된다).
    /// </remarks>
    function  SaveToJson: string;

    /// <summary>
    ///   JSON 문자열에서 트리를 복원한다. <b>기존 노드는 모두 제거된다.</b>
    /// </summary>
    /// <param name="AJson">SaveToJson 이 만든 형식의 JSON.</param>
    /// <exception cref="ETreeViewError">JSON 이 배열이 아니거나 파싱에 실패한 경우.</exception>
    procedure LoadFromJson(const AJson: string);

    /// <summary>트리 구조를 JSON 파일로 저장한다(UTF-8).</summary>
    /// <param name="AFileName">저장할 파일 경로.</param>
    procedure SaveToFile(const AFileName: string);

    /// <summary>JSON 파일에서 트리를 복원한다(UTF-8).</summary>
    /// <param name="AFileName">읽을 파일 경로.</param>
    /// <exception cref="ETreeViewError">파일이 없거나 JSON 이 올바르지 않은 경우.</exception>
    procedure LoadFromFile(const AFileName: string);

    /// <summary>
    ///   노드를 다른 위치로 옮긴다. 드래그앤드롭이 내부적으로 쓰는 것과 같은 경로다.
    /// </summary>
    /// <param name="ANode">옮길 노드.</param>
    /// <param name="ANewParent">새 부모. nil 이면 루트로 옮긴다.</param>
    /// <param name="AIndex">새 부모 안에서의 위치. -1 이면 맨 뒤.</param>
    /// <returns>옮겼으면 True. 자기 자신·후손으로 옮기려 하면 False.</returns>
    /// <remarks>
    ///   주의: <b>자기 후손으로는 옮길 수 없다.</b> 허용하면 트리에서 떨어져 나온 고리가 생겨
    ///   순회가 무한 루프에 빠지고, 소유 리스트가 노드를 두 번 해제한다.
    /// </remarks>
    function  MoveNode(ANode, ANewParent: TTreeNode; AIndex: Integer = -1): Boolean;

    /// <summary>노드 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트.</summary>
    property Images: TImageList read GetImages write SetImages;
  end;

  /// <summary>
  ///   범용 트리뷰. 단순 텍스트/아이콘 노드 표시.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TTreeView = class(TCustomTreeView)
  public
    /// <summary>
    ///   펼침 상태를 반영해 화면에 그릴 노드 목록을 다시 만듭니다.
    /// </summary>
    /// <remarks>노드를 코드로 바꾼 뒤 화면이 갱신되지 않으면 이것을 부르십시오.</remarks>
    procedure BuildFlatList; override;

    /// <summary>현재 선택된 노드(없으면 nil). 읽기 전용 객체 참조라 스트리밍하지 않습니다.</summary>
    property SelectedNode: TTreeNode read GetSelectedNode;
  published
    /// <summary>루트 노드. 폼 디자이너에서 트리를 단계별로 편집할 수 있습니다.</summary>
    property RootNodes;
    /// <summary>노드 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트. 비우면 노드의 IconName 을 쓴다.</summary>
    property Images;
    /// <summary>키보드로 노드를 옮기므로 기본으로 탭 정지점이다.</summary>
    property TabStop default True;
    { 주의: 조상(TCustomTreeView)에서 protected 로 선언된 프로퍼티를 여기서 published 로
      끌어올린다. protected 는 RTTI 가 없어 <b>디자이너에서 만질 수 없고</b>, .dfm 에 적으면
      "Property does not exist" 로 폼 로드가 통째로 실패한다.
      (Align/Color/Height 등 조상이 이미 published 한 것은 재선언 없이도 스트리밍된다 —
       DFM 리더가 클래스 계층을 거슬러 조상의 published RTTI 를 찾기 때문이다.) }
    property Align;
    property AllowDragReorder;
    property AllowNodeEdit;
    property AnimateCollapse;
    property Color;
    property DefaultLeafIcon;
    property ExpandGlyphKind;
    property ExpandMenu;
    property ExpandGlyphSize;
    property ExpandGlyphGap;
    property ExpandGlyphMargin;
    property ToggleOnNodeClick;
    property IconTogglesExpand;
    property ExpandGlyphStrong;
    property HeaderHeight;
    property Height;
    property MultiSelect;
    property NodeIndent;
    property NodeHeight;
    property ScrollBarOverlay;
    property SelectedIndex;
    property ShowCheckBoxes;
    property ShowTruncatedHints;
    property ShowExpandCollapse;
    property ShowHeader;
    property ShowSearch;
    property ShowStatusBar;
    property ShowTreeLines;
    property StatusHeight;
    property Visible;
    property Width;

    property OnCheckClick;
    property OnNodeCanDrop;
    property OnNodeContextMenu;
    property OnNodeDblClick;
    property OnNodeDragOut;
    property OnNodeExpand;
    property OnNodeDelete;
    property OnNodeEdited;
    property OnNodeMoved;
    property OnNodeSelected;
    property OnSearch;
    property OnSelectionChange;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.CommCtrl,   { TVM_EDITLABEL }
  System.Math,
  System.IOUtils,
  System.Json,     // JSON 저장/불러오기 — vendored JsonDataObjects 래퍼
  System.Lang,     // SLangDef — 헤더 버튼 힌트
  System.Hangul,   // HangulMatch — 필터의 초성 찾기
  Vcl.Style,
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  Vcl.Svg,
  Vcl.Bar,            { TPopupMenu — 펼치기/접기 기본 메뉴 }
  Vcl.ControlEvents;
{$ENDREGION}

const
  TV_DEFAULT_NODE_HEIGHT = 22;
  TV_DEFAULT_HEADER_HEIGHT = 30;
  TV_DEFAULT_STATUS_HEIGHT = 18;
  TV_DEFAULT_INDENT = 16;
  TV_ICON_SIZE = 14;
  TV_TEXT_LEFT = 20;  // 루트 노드(Depth 0) 확장 토글(원, TV_TOGGLE_SIZE)이 화면 밖으로 잘리지 않도록 좌측 거터 확보
  TV_TOGGLE_SIZE = 12;        // 확장/축소 토글 한 변의 기본값(96DPI 기준 px). ExpandGlyphSize>0 이면 그 값을 쓴다
  TV_TOGGLE_GAP = 6;          // 토글 우측 가장자리 ~ 아이콘/텍스트 시작(LX) 사이 간격 (96DPI 기준 px)
  TV_TOGGLE_MARGIN = 6;       // 루트 토글 왼쪽에 남길 최소 여백(96DPI 기준 px) — TextLeftPx 가 쓴다
  TV_LINE_ALPHA = 0.35;       // 트리 연결선 알파 — 본문 텍스트를 누르지 않을 만큼 옅게
  TV_SEL_BG_LEFT_INSET = 4;   // DrawSelectionBg 좌측 인셋 (96DPI 기준 px)
  TV_SEL_BG_TOP_INSET = 1;    // DrawSelectionBg 상단 인셋 (96DPI 기준 px)
  TV_SEL_BG_RIGHT_INSET = 2;  // DrawSelectionBg 우측 인셋 (96DPI 기준 px)
  TV_SEL_BG_BTM_INSET = 1;    // DrawSelectionBg 하단 인셋 (96DPI 기준 px)
  TV_ICON_TEXT_GAP = 4;        // 아이콘-텍스트 간격 (96DPI 기준 px)
  TV_CHECK_SIZE = 14;          // 체크박스 한 변 (96DPI 기준 px) — TListBox 와 같은 크기
  TV_CHECK_GAP = 4;            // 체크박스 우측 ~ 아이콘/텍스트 시작 간격 (96DPI 기준 px)
  TV_STATUS_PADDING = 6;       // 상태바 좌우 패딩 (96DPI 기준 px)
  TV_BADGE_H = 16;             // 줄 배지 높이 (96DPI 기준 px) — 글자 한 줄보다 조금 크게
  TV_BADGE_PAD = 6;            // 줄 배지 좌우 여백·글자와의 간격 (96DPI 기준 px)

{$REGION 'TTreeNode'}

constructor TTreeNode.Create(ACollection: TCollection);
begin
  inherited;

  FChildren := TTreeNodes.Create(Self);
  FImageIndex := -1;
end;

destructor TTreeNode.Destroy;
begin
  if FOwnsData then
  begin
    FreeAndNil(FData);
  end;

  FreeAndNil(FChildren);

  inherited;
end;

function TTreeNode.AddChild(const AText: string; const ASubText: string): TTreeNode;
begin
  Result := FChildren.Add(AText, ASubText);
end;

procedure TTreeNode.ApplyCheckToChildren;
begin
  for var LChild in FChildren do
  begin
    LChild.FChecked := FChecked;
    LChild.ApplyCheckToChildren;
  end;
end;

function TTreeNode.GetChecked: Boolean;
begin
  { 자식이 있으면 자손 집계가 답이다 — 자식 하나만 풀려도 부모는 체크가 아니다.
    자식이 아직 없는(지연 채움) 노드는 자기 값이 답. }
  if FChildren.Count = 0 then
  begin
    Exit(FChecked);
  end;

  Result := True;
  for var LChild in FChildren do
  begin
    if not LChild.GetChecked then
    begin
      Exit(False);
    end;
  end;
end;

function TTreeNode.GetCheckState: TCheckGlyphState;
begin
  if FChildren.Count = 0 then
  begin
    if FChecked then
    begin
      Result := cgsChecked;
    end
    else
    begin
      Result := cgsUnchecked;
    end;

    Exit;
  end;

  var LAllChecked := True;
  var LAnyChecked := False;
  for var LChild in FChildren do
  begin
    case LChild.GetCheckState of
      cgsChecked:
        LAnyChecked := True;
      cgsUnchecked:
        LAllChecked := False;
    else
      { 부분 체크인 자식이 하나라도 있으면 부모도 곧바로 부분 체크다. }
      Exit(cgsIndeterminate);
    end;
  end;

  if LAllChecked then
  begin
    Result := cgsChecked;
  end
  else
  if LAnyChecked then
  begin
    Result := cgsIndeterminate;
  end
  else
  begin
    Result := cgsUnchecked;
  end;
end;

function TTreeNode.GetDepth: Integer;
begin
  Result := 0;

  var LParent := GetParent;
  while Assigned(LParent) do
  begin
    Inc(Result);
    LParent := LParent.Parent;
  end;
end;

function TTreeNode.GetDisplayName: string;
begin
  if FText <> '' then
  begin
    Result := FText;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TTreeNode.GetParent: TTreeNode;
begin
  { 부모는 이 노드가 담긴 컬렉션의 주인이다 — 루트 목록의 주인은 트리 컨트롤이다. }
  Result := nil;
  if Assigned(Collection) and (Collection.Owner is TTreeNode) then
  begin
    Result := TTreeNode(Collection.Owner);
  end;
end;

procedure TTreeNode.SetChecked(AValue: Boolean);
begin
  { 값이 같아도 전파는 한다 — 게터가 자손 집계라, 자식만 어긋난 상태(부모 True·자식 일부 False)
    에서 True 를 다시 써 맞출 수 있어야 한다. }
  FChecked := AValue;
  ApplyCheckToChildren;

  var LTree := TreeView;
  if Assigned(LTree) then
  begin
    LTree.InvalidateTree;
  end;
end;

procedure TTreeNode.SetChildren(AValue: TTreeNodes);
begin
  FChildren.Assign(AValue);
end;

procedure TTreeNode.SetExpanded(AValue: Boolean);
begin
  if FExpanded <> AValue then
  begin
    FExpanded := AValue;

    { 주의: <c>Changed(<b>True</b>)</c> 다 — 펼침은 <b>표시 목록 전체가 바뀌는</b> 일이다.
      한 항목의 값이 바뀐 것으로 알리면(<c>False</c>) 다시 그리기만 하고
      <c>FFlatNodes</c> 는 그대로라, <b>코드로 <c>Expanded := True</c> 를 해도 자식이
      나타나지 않는다</b>(마우스로 토글하는 길은 BuildFlatList 를 직접 불러 가려져 있었다).
      TTreeNodes.Update 가 AItem=nil 을 「구조가 바뀜」으로 읽어 목록을 다시 만든다.
      주의: <b>자식 노드는 그 길로 목록이 만들어지지 않는다</b> — 자식 컬렉션의 Update 는 지워진 것이
      있을 때만 다시 만든다(늘기만 한 경우를 거르려고). 그래서 여기서 직접 다시 만든다. }
    Changed(True);

    if (Collection.Owner is TTreeNode) and HasChildren then
    begin
      var LTree := TreeView;
      if Assigned(LTree) then
      begin
        LTree.RebuildFlatFromCollection;
      end;
    end;
  end;
end;

procedure TTreeNode.SetBadge(const AValue: string);
begin
  if FBadge <> AValue then
  begin
    FBadge := AValue;
    Changed(False);
  end;
end;

procedure TTreeNode.SetBold(AValue: Boolean);
begin
  if FBold <> AValue then
  begin
    FBold := AValue;
    Changed(False);
  end;
end;

procedure TTreeNode.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TTreeNode.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TTreeNode.SetSubText(const AValue: string);
begin
  if FSubText <> AValue then
  begin
    FSubText := AValue;
    Changed(False);
  end;
end;

procedure TTreeNode.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    FTextWidthStamp := 0;
    Changed(False);
  end;
end;

function TTreeNode.TreeView: TCustomTreeView;
begin
  Result := nil;

  var LCollection := Collection;
  while Assigned(LCollection) do
  begin
    var LOwner := LCollection.Owner;
    if LOwner is TCustomTreeView then
    begin
      Exit(TCustomTreeView(LOwner));
    end;

    if not (LOwner is TTreeNode) then
    begin
      Exit;
    end;

    LCollection := TTreeNode(LOwner).Collection;
  end;
end;

{$ENDREGION}

{$REGION 'TTreeNodes'}

function TTreeNodes.TEnumerator.GetCurrent: TTreeNode;
begin
  Result := FCollection[FIndex];
end;

function TTreeNodes.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCollection.Count;
end;

constructor TTreeNodes.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TTreeNode);
end;

function TTreeNodes.Add: TTreeNode;
begin
  Result := TTreeNode(inherited Add);
end;

function TTreeNodes.Add(const AText: string; const ASubText: string): TTreeNode;
begin
  Result := Add;
  Result.Text := AText;
  Result.SubText := ASubText;
end;

function TTreeNodes.GetEnumerator: TEnumerator;
begin
  Result.FCollection := Self;
  Result.FIndex := -1;
end;

procedure TTreeNodes.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  if AAction in [cnDeleting, cnExtracting] then
  begin
    FRemovedSinceUpdate := True;
  end;

  inherited;
end;

procedure TTreeNodes.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 주의: 일부 세터는 이미 TreeView.InvalidateTree 를 직접 부르고, 일부는 Changed 만 부른다 —
    두 갈래가 섞여 있어 후자만 조용히 갱신되지 않았다. 여기로 모은다. }
  var LOwner := GetOwner;

  { 주의: <b>자식 컬렉션의 소유자는 트리가 아니라 부모 노드다.</b> 자식 노드가 지워졌을 때도 표시 목록을
    다시 만들어야 한다 — 그러지 않으면 <c>FFlatNodes</c> 에 해제된 노드 포인터가 남는다.
    주의: 자식이 <b>늘기만</b> 한 경우는 다시 만들지 않는다 — 남는 포인터가 없고, 노드 수만 개를
      하나씩 붙일 때마다 목록 전체를 다시 만들게 된다. }
  if LOwner is TTreeNode then
  begin
    if (AItem = nil) and FRemovedSinceUpdate then
    begin
      FRemovedSinceUpdate := False;

      var LTree := TTreeNode(LOwner).TreeView;
      if Assigned(LTree) then
      begin
        LTree.RebuildFlatFromCollection;
      end;
    end;

    Exit;
  end;

  FRemovedSinceUpdate := False;

  if LOwner is TCustomTreeView then
  begin
    { 주의: <b>구조가 바뀐 것과 값이 바뀐 것을 갈라야 한다.</b> RTL 규약상
      <c>AItem = nil</c> 이면 <b>목록 전체</b>가 바뀐 것이다(추가·삭제·Clear·EndUpdate).
      그때는 표시 목록을 <b>다시 만들어야</b> 한다 — 다시 그리기만 하면 지워진 노드의
      <b>해제된 포인터</b>가 <c>FFlatNodes</c> 에 남아 그것을 걷다가 AV 가 난다
      (RebuildFlatFromCollection 의 설명 참조).
      주의: <c>AItem &lt;&gt; nil</c>(글자·아이콘 같은 한 항목의 값)에 목록을 다시 만들면
      이름 편집이 취소되고 애니가 끊긴다 — 그때는 다시 그리기만 한다. }
    if AItem = nil then
    begin
      TCustomTreeView(LOwner).RebuildFlatFromCollection;
    end
    else
    begin
      TCustomTreeView(LOwner).InvalidateTree;
    end;
  end
  else
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

function TTreeNodes.GetItem(AIndex: Integer): TTreeNode;
begin
  Result := TTreeNode(inherited Items[AIndex]);
end;

function TTreeNodes.IndexOf(ANode: TTreeNode): Integer;
begin
  if Assigned(ANode) and (ANode.Collection = Self) then
  begin
    Result := ANode.Index;
  end
  else
  begin
    Result := -1;
  end;
end;

procedure TTreeNodes.SetItem(AIndex: Integer; AValue: TTreeNode);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TTreeNode(계속)'}

function TTreeNode.HasChildren: Boolean;
begin
  { 주의: <c>Assigned</c> 를 뺄 수 없다. <c>Destroy</c> 가 <c>FreeAndNil(FChildren)</c> 로
    필드를 <b>먼저 nil 로 만든 뒤</b> 자식 컬렉션을 해제하는데, 그 해제가 <c>Changed</c> 를
    내어 트리 배치가 다시 돌 수 있다 — 그 순간 이 노드의 <c>FChildren</c> 은 nil 이다.
    표시 목록이 낡아 죽은 노드를 걷는 경우도 같은 자리로 온다. }
  Result := Assigned(FChildren) and (FChildren.Count > 0);
end;

{$ENDREGION}

{$REGION 'TCustomTreeView'}

procedure TCustomTreeView.SetStatusText(const AValue: string);
begin
  if FStatusText <> AValue then
  begin
    FStatusText := AValue;

    { 값만 바꾸고 끝내지 않는다 — 이 값으로 배치·글자가 정해진다. }
    InvalidateTree;
  end;
end;

procedure TCustomTreeView.SetStatusHeight(AValue: Integer);
begin
  if FStatusHeight <> AValue then
  begin
    FStatusHeight := AValue;

    { 값만 바꾸고 끝내지 않는다 — 이 값으로 배치·글자가 정해진다. }
    InvalidateTree;
  end;
end;

function TCustomTreeView.IsDefaultLeafIconStored: Boolean;
begin
  Result := FDefaultLeafIcon <> 'file';
end;

function TCustomTreeView.IsHeaderHeightStored: Boolean;
begin
  Result := FHeaderHeight <> MulDiv(TV_DEFAULT_HEADER_HEIGHT, CurrentPPI, 96);
end;

function TCustomTreeView.IsNodeIndentStored: Boolean;
begin
  Result := FNodeIndent <> MulDiv(TV_DEFAULT_INDENT, CurrentPPI, 96);
end;

function TCustomTreeView.IsRootNodesStored: Boolean;
begin
  Result := FRootNodes.Count > 0;
end;

function TCustomTreeView.IsStatusHeightStored: Boolean;
begin
  Result := FStatusHeight <> MulDiv(TV_DEFAULT_STATUS_HEIGHT, CurrentPPI, 96);
end;

procedure TCustomTreeView.SetDefaultLeafIcon(const AValue: string);
begin
  if FDefaultLeafIcon <> AValue then
  begin
    FDefaultLeafIcon := AValue;

    { 아이콘이 붙고 떨어지면 글자의 왼쪽 자리도 함께 움직인다 — 다시 재고 다시 그린다. }
    InvalidateTree;
  end;
end;

procedure TCustomTreeView.SetNodeIndent(AValue: Integer);
begin
  if FNodeIndent <> AValue then
  begin
    FNodeIndent := AValue;

    { 값만 바꾸고 끝내지 않는다 — 이 값으로 배치·글자가 정해진다. }
    InvalidateTree;
  end;
end;

function TCustomTreeView.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

function TCustomTreeView.IsDefaultColor(AValue: TColor): Boolean;
begin
  { 목록이 앉는 바탕이다 — 테마의 색으로 그린다 }
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

constructor TCustomTreeView.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque, csAcceptsControls];
  FImagesLink := TImageListLink.Create(Self);
  FRootNodes := TTreeNodes.Create(Self);
  FFlatNodes := TList<TTreeNode>.Create;
  FFilteredNodes := TList<TTreeNode>.Create;
  { 레이아웃 필드: 96DPI 기본값을 현재 PPI 로 초기화 — 물리 픽셀로 보관 }
  FHeaderHeight := MulDiv(TV_DEFAULT_HEADER_HEIGHT, CurrentPPI, 96);
  FStatusHeight := MulDiv(TV_DEFAULT_STATUS_HEIGHT, CurrentPPI, 96);
  FNodeIndent   := MulDiv(TV_DEFAULT_INDENT, CurrentPPI, 96);
  FAnimateCollapse := True;
  FAnimNode := nil;
  FSelectedIndex := -1;
  FSelAnchor := -1;
  FHoverIndex := -1;
  FDropTargetIndex := -1;
  { 체크박스·다중 선택·이름 편집은 모두 옵트인 — 기존 앱의 동작을 바꾸지 않는다. }
  FMultiSelect := False;
  FScrollBarOverlay := False;
  ScrollBarAutoHide := FScrollBarOverlay;
  FShowCheckBoxes := False;
  FShowTruncatedHints := True;
  FAllowNodeEdit := False;
  FEditNode := nil;
  FNodeEditor := nil;
  { 헤더(검색 + 모두펼치기)는 <b>기본 숨김</b>이다(리뷰 324). 트리 자체를 쓰려는 대부분의
    경우에 헤더가 얹혀 나오면 어색하고, 필요한 화면에서만 ShowHeader 로 켜면 된다. }
  FShowHeader := False;
  FShowSearch := False;
  { 바닥 상태 표시줄도 같은 이유로 <b>기본 숨김</b>이다 — StatusText 를 쓰지 않는 앱에서는
    글자 없는 회색 띠만 남는다. }
  FShowStatusBar := False;
  FShowExpandCollapse := True;
  { 기본 [+]/[−] 박스 스타일 — published default 와 일치. }
  FExpandGlyphKind := egkRoundRectSign;
  FExpandMenu := True;

  { 주의: 기본은 행 아무 데나 눌러도 펼쳐진다(ToggleOnNodeClick 주석). }
  FToggleOnNodeClick := True;
  FExpandGlyphSize := 0;      // 0 = TV_TOGGLE_SIZE(12)
  FExpandGlyphGap := 0;       // 0 = TV_TOGGLE_GAP(6)
  FShowTreeLines := False;    // 연결선은 옵트인 — TTreeList 와 같은 기본값
  { 잎 노드의 기본 아이콘. 빈 문자열로 두면 아이콘도 그 자리도 사라진다. }
  FDefaultLeafIcon := 'file';
  ScrollBarVisible := sbvVertical;
  TabStop := True;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 200;
  Height := 250;
end;

destructor TCustomTreeView.Destroy;
begin
  FreeAndNil(FExpandMenuOwn);
  FDragNode := nil;  // FFlatNodes 원소 약참조 — dangling 방지
  FOutNode := nil;

  // 진행 중인 reveal 애니를 먼저 해제한다(TValueAnimator.Destroy 가 내부 생존 플래그로 콜백
  // 재진입까지 방어하므로 순서 자체는 중요하지 않지만, FAnimNode 를 더 이상 참조하지 않는
  // 상태로 명시적으로 정리한다).
  { 진행 중인 애니메이션을 끊는다(엔진이 대상 파괴도 감시하지만 명시적으로). }
  TAnimate.Stop(Self);
  FAnimNode := nil;

  FreeAndNil(FImagesLink);
  { 참조 nil — inherited 이 자식 컨트롤(FSearchBox/FExpandBtn/FNodeEditor) 파괴.
    FFilteredNodes 등은 inherited 이후 해제(KI-1 패턴 준수). }
  FSearchBox := nil;
  FExpandBtn := nil;
  FEditNode := nil;    // FFlatNodes 원소 약참조 — dangling 방지
  FNodeEditor := nil;

  inherited;

  FreeAndNil(FFilteredNodes);
  FreeAndNil(FFlatNodes);
  FreeAndNil(FRootNodes);
end;

function TCustomTreeView.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomTreeView.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TCustomTreeView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

{ ---- Flat List ---- }

procedure TCustomTreeView.SetRootNodes(AValue: TTreeNodes);
begin
  FRootNodes.Assign(AValue);
  BuildFlatList;
  UpdateContentHeight;
  InvalidateTree;
end;

procedure TCustomTreeView.RebuildFlatFromCollection;
begin
  if (csDestroying in ComponentState) or FFlatRebuilding or (FFlatRebuildLock > 0) then
  begin
    Exit;
  end;

  FFlatRebuilding := True;
  try
    BuildFlatList;   // FFlatNodes 를 새로 만들고 콘텐츠 크기까지 다시 잡는다
  finally
    FFlatRebuilding := False;
  end;

  if HandleAllocated then
  begin
    var LR := Rect(0, EffectiveHeaderHeight, Width, Height);
    Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
  end;
end;

procedure TCustomTreeView.BuildFlatList;
begin
  // 외부 트리거(ExpandAll/CollapseAll/필터/키보드 등)로 진행 중이던 reveal 애니가 무효화될 수
  // 있다(FAnimNode 가 가리키던 노드의 배치가 옛 상태를 가리킴). 안전하게 정지(콜백 없음)하고
  // 애니 없이 이 BuildFlatList 결과로 확정한다.
  StopAnimIfActive;

  { 주의: 이름 편집 중이었다면 취소한다 — 목록이 다시 만들어지면 편집 중이던 노드의 행 위치가
    바뀌거나 아예 사라진다. 편집기만 옛 자리에 남으면 엉뚱한 노드를 고치는 것처럼 보인다. }
  EndNodeEdit(False);

  { 주의: 선택은 행 번호(FSelectedIndex)로 들고 있다 — 목록이 다시 만들어지면 <b>같은 노드</b>를
    다시 가리키게 한다. 그러지 않으면 위쪽 가지가 펼쳐지거나 접힌 뒤 선택이 엉뚱한 노드로 옮겨 간다
    (옵션 창: 편집기를 고른 뒤 다른 가지를 펼치면 「언어」가 선택됨). }
  var LKeep: TTreeNode := nil;
  var LOld := GetDisplayNodes;
  if (FSelectedIndex >= 0) and (FSelectedIndex < LOld.Count) then
    LKeep := LOld[FSelectedIndex];

  FFlatNodes.Clear;
  for var I := 0 to FRootNodes.Count - 1 do
    BuildFlatListRecursive(FRootNodes[I]);

  { 주의: 필터가 켜져 있으면 반드시 다시 건다. FFlatNodes 만 새로 만들고 FFilteredNodes 를
    그대로 두면, 표시 목록(GetDisplayNodes)이 필터본을 가리키므로 노드가 추가·삭제된 뒤에도
    <b>옛 노드 포인터</b>를 그리고 히트테스트하고 UIA 로 낸다 — 삭제된 노드면 해제된 메모리를 읽는다. }
  if FFilterText <> '' then
  begin
    ApplyFilter;
  end;

  if Assigned(LKeep) then
  begin
    var LNew := GetDisplayNodes;
    { 사라진 노드(지워졌을 수 있다 — 포인터만 비교하고 따라가지 않는다)면 예전대로 행 번호를 둔다 }
    var LAt := LNew.IndexOf(LKeep);
    if LAt >= 0 then
      FSelectedIndex := LAt;
  end;

  UpdateStatusText;
  UpdateContentHeight;
end;

{ ---- Expand/Collapse Animation ---- }

function TCustomTreeView.CanAnimateCollapse: Boolean;
begin
  // AnimateCollapse=False, 로딩 중(DFM 스트리밍), 핸들 미할당(아직 화면에 붙지 않은 동적 컨트롤)
  // 이면 애니메이션 없이 즉시 전환한다.
  Result := FAnimateCollapse and HandleAllocated and not (csLoading in ComponentState);
end;

procedure TCustomTreeView.StopAnimIfActive;
begin
  if FAnimNode = nil then
  begin
    Exit;
  end;

  TAnimate.Stop(Self);

  FAnimNode := nil;
end;

procedure TCustomTreeView.FinalizeCollapseAnim;
begin
  if FAnimNode = nil then
  begin
    Exit;
  end;

  var LNode := FAnimNode;
  var LWasCollapsing := not FAnimExpanding;

  FAnimNode := nil;

  { OnDone 콜백 안에서 불린 경우 이미 끝난 상태라 no-op — 그 외(KeyDown 조기 확정) 경로에선
    실제로 트랙을 지워 이후 OnDone 이 중복 호출되지 않게 한다. }
  TAnimate.Stop(Self);

  if LWasCollapsing then
  begin
    LNode.Expanded := False;
    DoNodeCollapse(LNode);
  end;

  // 최종 상태 확정 — 정확한 FFlatNodes/콘텐츠 크기.
  BuildFlatList;

  var LNodes := GetDisplayNodes;
  if FSelectedIndex >= LNodes.Count then
  begin
    FSelectedIndex := LNodes.Count - 1;
  end;

  InvalidateTree;
end;

procedure TCustomTreeView.ComputeAnimBlock(AIndex: Integer; out ABlockTop, ABlockH: Integer);
begin
  // TreeView 는 진짜 트리(자식 Depth > 부모 Depth)라 Depth 비교만으로 자식 블록을 구할 수 있다
  // (NavView 의 그룹헤더 특수분기 불필요). 손자까지 포함(부모보다 깊은 연속 행 전부).
  var LNodes := GetDisplayNodes;

  ABlockTop := 0;
  for var I := 0 to AIndex do
  begin
    Inc(ABlockTop, GetNodeHeight(LNodes[I]));
  end;

  ABlockH := 0;

  var LDepth := LNodes[AIndex].Depth;
  for var I := AIndex + 1 to LNodes.Count - 1 do
  begin
    if LNodes[I].Depth <= LDepth then
    begin
      Break;
    end;

    Inc(ABlockH, GetNodeHeight(LNodes[I]));
  end;
end;

procedure TCustomTreeView.ToggleNodeExpand(ANode: TTreeNode; AIndex: Integer);
begin
  var LExpanding := not ANode.Expanded;

  if not CanAnimateCollapse then
  begin
    if LExpanding then
    begin
      ANode.Expanded := True;
      DoNodeExpand(ANode);
    end
    else
    begin
      ANode.Expanded := False;
      DoNodeCollapse(ANode);
    end;

    BuildFlatList;

    var LNodes := GetDisplayNodes;
    if FSelectedIndex >= LNodes.Count then
    begin
      FSelectedIndex := LNodes.Count - 1;
    end;

    Exit;
  end;

  if LExpanding then
  begin
    // 펼침 — Expanded 를 즉시 반영하고 BuildFlatList 해 표시 목록이 자식을 포함한 확장 상태가
    // 되게 한다. AIndex 이전 행은 이 BuildFlatList 로 바뀌지 않으므로 그대로 유효하다.
    ANode.Expanded := True;
    DoNodeExpand(ANode);
    BuildFlatList;
  end;
  // 접힘 — 여기서는 Expanded/BuildFlatList 를 건드리지 않는다(표시 목록은 이미 확장 상태이므로
  // 그대로 자식 블록 계산에 쓴다). 최종 확정은 StartCollapseAnim 의 OnDone 이 담당한다.

  StartCollapseAnim(ANode, AIndex, LExpanding);
end;

procedure TCustomTreeView.StartCollapseAnim(ANode: TTreeNode; AIndex: Integer; AExpanding: Boolean);
begin
  // 진행 중이던 애니를 안전하게 정지(콜백 없음)한 뒤 새로 시작한다(점프는 감수 — MouseDown 이
  // 애니 진행 중 본문 클릭을 무시하므로 사용자 재토글로는 사실상 발생하지 않지만, 방어적으로 유지).
  TAnimate.Stop(Self);

  FAnimNode := nil;

  var LBlockTop: Integer;
  var LBlockH: Integer;
  ComputeAnimBlock(AIndex, LBlockTop, LBlockH);

  if LBlockH <= 0 then
  begin
    // 자식 행이 없다(필터로 모두 숨김 등) — 애니메이션 없이 즉시 확정한다.
    if not AExpanding then
    begin
      ANode.Expanded := False;
      DoNodeCollapse(ANode);
      BuildFlatList;

      var LNodes := GetDisplayNodes;
      if FSelectedIndex >= LNodes.Count then
      begin
        FSelectedIndex := LNodes.Count - 1;
      end;
    end;

    Exit;
  end;

  FAnimNode := ANode;
  FAnimBlockTop := LBlockTop;
  FAnimBlockH := LBlockH;
  FAnimExpanding := AExpanding;
  FAnimExpandedContentH := ContentHeight;
  FAnimContentWidth := CalcContentWidth(GetDisplayNodes);

  if AExpanding then
  begin
    FAnimProgress := 0;
  end
  else
  begin
    FAnimProgress := 1;
  end;

  // 첫 타이머 틱을 기다리지 않고 progress=0(펼침)/1(접힘) 상태의 콘텐츠 높이를 즉시 반영한다.
  UpdateAnimContentSize;
  Invalidate;

  { 전역 엔진이 굴린다 — 컨트롤마다 타이머를 두지 않는다. }
  TAnimate.Run(Self, 200, ekOutCubic,
    procedure(AEased: Single)
    begin
      if FAnimExpanding then
      begin
        FAnimProgress := AEased;
      end
      else
      begin
        FAnimProgress := 1 - AEased;
      end;

      UpdateAnimContentSize;
      Invalidate;
    end,
    procedure
    begin
      FinalizeCollapseAnim;
    end);
end;

procedure TCustomTreeView.UpdateAnimContentSize;
begin
  var LHiddenPx := FAnimBlockH - Round(FAnimProgress * FAnimBlockH);

  SetContentSize(FAnimContentWidth, FAnimExpandedContentH - LHiddenPx);
end;

procedure TCustomTreeView.SetAnimateCollapse(const AValue: Boolean);
begin
  FAnimateCollapse := AValue;
end;

procedure TCustomTreeView.BuildFlatListRecursive(ANode: TTreeNode);
begin
  FFlatNodes.Add(ANode);
  if ANode.Expanded then
  begin
    for var I := 0 to ANode.Children.Count - 1 do
      BuildFlatListRecursive(ANode.Children[I]);
  end;
end;

function TCustomTreeView.GetDisplayNodes: TList<TTreeNode>;
begin
  if (FFilterText <> '') and (FFilteredNodes.Count > 0) then
    Result := FFilteredNodes
  else
    Result := FFlatNodes;
end;

function TCustomTreeView.GetSelectedNode: TTreeNode;
var
  LNodes: TList<TTreeNode>;
begin
  LNodes := GetDisplayNodes;
  if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
    Result := LNodes[FSelectedIndex]
  else
    Result := nil;
end;

function TCustomTreeView.GetNodeAt(AY: Integer): Integer;
var
  LY, LH: Integer;
  LNodes: TList<TTreeNode>;
begin
  Result := -1;
  LNodes := GetDisplayNodes;
  LY := EffectiveHeaderHeight - ScrollTop;
  for var I := 0 to LNodes.Count - 1 do
  begin
    LH := GetNodeHeight(LNodes[I]);
    if (AY >= LY) and (AY < LY + LH) then
      Exit(I);
    Inc(LY, LH);
    if LY > Height then
      Break;
  end;
end;

function TCustomTreeView.NodeAtPos(AX, AY: Integer): TTreeNode;
begin
  Result := nil;

  var LNodes := GetDisplayNodes;
  var LIndex := GetNodeAt(AY);
  if (LIndex < 0) or (LIndex >= LNodes.Count) then
  begin
    Exit;
  end;

  // 상태표시줄 위로 넘어간 자리는 노드가 아니다 — GetNodeAt 은 세로 누적만 보므로
  // 여기서 한 번 더 자른다.
  if AY >= Height - EffectiveStatusHeight then
  begin
    Exit;
  end;

  Result := LNodes[LIndex];
end;

procedure TCustomTreeView.CMHintShow(var AMsg: TCMHintShow);
begin
  var LNode := NodeAtPos(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);

  // 노드에 힌트가 없어도 글자가 잘려 있으면 전체 글자를 보인다(ShowTruncatedHints).
  var LText := '';
  if Assigned(LNode) then
  begin
    LText := LNode.Hint;

    if (LText = '') and FShowTruncatedHints and LNode.FTextTruncated then
    begin
      LText := LNode.Text;
    end;
  end;

  if LText = '' then
  begin
    // 주의: 처리하지 않고 넘긴다 — 그래야 컨트롤 자신의 Hint 가 뜬다.
    inherited;

    Exit;
  end;

  AMsg.HintInfo.HintStr := LText;
  { 주의: <b>커서 사각형을 그 행으로 좁힌다.</b> 기본값은 컨트롤 전체라, 한 노드에서 힌트가
    뜬 뒤 다른 노드로 옮겨도 VCL 이 "같은 자리"로 보고 <b>다시 묻지 않는다</b> — 옆
    노드에 엉뚱한 설명이 붙어 있는 것처럼 보인다. }
  AMsg.HintInfo.CursorRect := NodeRowRect(GetNodeAt(AMsg.HintInfo.CursorPos.Y));
  AMsg.HintInfo.ReshowTimeout := 0;
  AMsg.Result := 0;
end;

function TCustomTreeView.GetNodeHasChildren(ANode: TTreeNode): Boolean;
begin
  Result := ANode.HasChildren;
end;

function TCustomTreeView.GetNodeHeight(ANode: TTreeNode): Integer;
begin
  { 96DPI 기준 값을 현재 PPI 로 스케일. 0 이면 기본값(NodeHeight 설명 참조). }
  if FNodeHeight > 0 then
  begin
    Exit(MulDiv(FNodeHeight, CurrentPPI, 96));
  end;

  Result := MulDiv(TV_DEFAULT_NODE_HEIGHT, CurrentPPI, 96);
end;

procedure TCustomTreeView.SetNodeHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FNodeHeight = AValue then
  begin
    Exit;
  end;

  FNodeHeight := AValue;

  { 주의: <b>표시 목록을 다시 만들 필요는 없다</b> — 줄 수는 그대로다. 다만 내용 높이가 바뀌므로
    스크롤 범위를 다시 잡고 그린다. }
  UpdateContentHeight;
  InvalidateTree;
end;

function TCustomTreeView.IsExpandable(ANode: TTreeNode): Boolean;
begin
  Result := GetNodeHasChildren(ANode);
end;

{ ---- Content Height ---- }

/// <summary>
///   가로 스크롤 범위를 위해 표시 중인 노드들의 최대 가로 폭(들여쓰기+아이콘+텍스트)을 잰다.
///   <see cref="PaintNode"/> 의 LX 계산과 동일한 규칙을 따른다(아이콘 유무 판정 포함) — 두 곳이
///   달라지면 스크롤 범위와 실제 렌더 폭이 어긋나므로 로직 변경 시 함께 맞출 것.
/// </summary>
function TCustomTreeView.CalcContentWidth(ANodes: TList<TTreeNode>): Integer;
begin
  Result := 0;
  if ANodes.Count = 0 then
  begin
    Exit;
  end;

  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  { 주의: 배율까지 세운다 — 글꼴만 세우면 캔버스를 만든 순간의 PPI 로 재어 가로 스크롤 범위가 어긋난다. }
  PrepareCanvasFont;

  var LIconSize := MulDiv(TV_ICON_SIZE, CurrentPPI, 96);
  var LTextLeft := TextLeftPx;
  var LIconTextGap := MulDiv(TV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LTrailPad := MulDiv(12, CurrentPPI, 96);

  { 체크박스가 켜져 있으면 모든 행이 그만큼 넓어진다 — PaintNode 와 같은 값을 쓴다. }
  var LCheckSpace := CheckBoxSpace;

  { 주의: 이 함수는 <c>InvalidateTree</c> 마다 온다 — 노드 하나의 체크·선택이 바뀔 때마다 전 노드의 글자 폭을
    다시 재면 노드 수에 비례해 느려진다. 폭은 노드에 적어 두고, 글자가 바뀐 노드와 글꼴·배율이 바뀐 뒤에만
    다시 잰다. }
  var LScaledPPI := ControlPPI;
  if (FMeasureStamp = 0) or (FMeasureFontName <> Font.Name) or (FMeasureFontSize <> Font.Size) or
    (FMeasurePPI <> LScaledPPI) then
  begin
    FMeasureFontName := Font.Name;
    FMeasureFontSize := Font.Size;
    FMeasurePPI := LScaledPPI;
    Inc(FMeasureStamp);
    if FMeasureStamp = 0 then
    begin
      FMeasureStamp := 1;
    end;
  end;

  for var LNode in ANodes do
  begin
    var LW := LTextLeft + LNode.Depth * FNodeIndent + LCheckSpace;

    if Assigned(NodeIconBitmap(LNode)) or
      (ItemIcon(FImagesLink.Images, LNode.ImageIndex, LNode.IconName) <> nil) or
      ((FDefaultLeafIcon <> '') and not GetNodeHasChildren(LNode)) then
    begin
      Inc(LW, LIconSize + LIconTextGap);
    end;

    if LNode.FTextWidthStamp <> FMeasureStamp then
    begin
      LNode.FTextWidth := D2D.TextWidth(LNode.Text);
      LNode.FTextWidthStamp := FMeasureStamp;
    end;

    Inc(LW, LNode.FTextWidth + LTrailPad);

    if LW > Result then
    begin
      Result := LW;
    end;
  end;
end;

procedure TCustomTreeView.UpdateContentHeight;
var
  LNodes: TList<TTreeNode>;
  LTotalH: Integer;
begin
  LNodes := GetDisplayNodes;
  LTotalH := 0;
  for var I := 0 to LNodes.Count - 1 do
    Inc(LTotalH, GetNodeHeight(LNodes[I]));

  { 뷰포트가 이미 헤더/상태바를 제외하므로 노드 높이만. 가로 폭은 CalcContentWidth 로 측정 }
  SetContentSize(CalcContentWidth(LNodes), LTotalH);
end;

procedure TCustomTreeView.UpdateStatusText;
begin
  { 서브클래스에서 상태 텍스트 갱신 }
end;

function TCustomTreeView.EffectiveHeaderHeight: Integer;
begin
  if FShowHeader then
    Result := FHeaderHeight
  else
    Result := 0;
end;

function TCustomTreeView.EffectiveStatusHeight: Integer;
begin
  if FShowStatusBar then
    Result := FStatusHeight
  else
    Result := 0;
end;

function TCustomTreeView.ScrollViewportRect: TRect;
begin
  Result := Rect(0, EffectiveHeaderHeight, ClientWidth, ClientHeight - EffectiveStatusHeight);

  { 오버레이가 아니면 세로 바가 <b>자기 자리</b>를 차지한다 — 노드 영역을 그 폭만큼 좁혀
    글자·선택 배경이 바 밑으로 들어가지 않게 한다. 바가 없으면 좁히지 않는다. }
  if (not FScrollBarOverlay) and HasVScroll then
  begin
    Dec(Result.Right, EffectiveScrollBarWidth);
  end;
end;

function TCustomTreeView.ScrollBarBoundsRect: TRect;
begin
  Result := Rect(0, EffectiveHeaderHeight, ClientWidth, ClientHeight - EffectiveStatusHeight);
end;

procedure TCustomTreeView.SetScrollBarOverlay(AValue: Boolean);
begin
  if FScrollBarOverlay = AValue then
  begin
    Exit;
  end;

  FScrollBarOverlay := AValue;

  { 주의: 자리를 비워 둔 띠에서 바를 숨기면 빈 홈만 남아 어디까지 내려왔는지 보이지 않는다 —
    자리를 차지하면 늘 보이고, 겹치면 가리킬 때만 보인다(TMemo·TGrid sbsAuto·편집기와 같은 짝). }
  ScrollBarAutoHide := AValue;

  { 노드 영역 폭이 달라지므로 스크롤 범위까지 다시 잡는다. }
  InvalidateTree;
end;

procedure TCustomTreeView.RecalcHeaderLayout;
begin
  if not FShowHeader then
  begin
    if Assigned(FSearchBox) then
      FSearchBox.Visible := False;
    if Assigned(FExpandBtn) then
      FExpandBtn.Visible := False;
    Exit;
  end;

  { 헤더 내부 레이아웃 상수 — 96DPI 기준값을 현재 PPI 로 스케일 }
  var LSearchMargin := MulDiv(4, CurrentPPI, 96);
  var LSearchHeight := MulDiv(22, CurrentPPI, 96);
  var LExpandBtnW   := MulDiv(24, CurrentPPI, 96);
  var LExpandBtnH   := MulDiv(24, CurrentPPI, 96);

  var LBtnY := (FHeaderHeight - LExpandBtnH) div 2;

  { 확장/축소 버튼 — 헤더 우측 }
  var LBtnRight: Integer;
  if FShowExpandCollapse then
  begin
    if FExpandBtn = nil then
    begin
      FExpandBtn := TImageButton.Create(Self);
      FExpandBtn.Parent := Self;
      { 주의: 트리 <b>안쪽</b> 장식이라 탭 순회에 넣지 않는다 — 넣으면 트리를 지나갈 때마다
        탭이 한 번 더 서서 목록 이동이 끊긴다. 베이스(TFlatButton)의 기본은
        <b>탭을 받는다</b> 이므로 여기서 명시적으로 뺀다. }
      FExpandBtn.TabStop := False;
      FExpandBtn.IconName := 'arrow-double-down';
      FExpandBtn.OnClick := DoExpandBtnClick;
      { 아이콘만으로는 용도를 알 수 없어 힌트로 밝힌다. }
      FExpandBtn.ShowHint := True;
      FExpandBtn.Hint := SLangDef('treeview.expand_all', '모두 확장');
    end;
    { DPI 변경 시에도 갱신되도록 항상 재계산 }
    FExpandBtn.IconSize := MulDiv(TV_ICON_SIZE, CurrentPPI, 96);

    FExpandBtn.SetBounds(Width - LExpandBtnW - LSearchMargin,
      LBtnY, LExpandBtnW, LExpandBtnH);
    FExpandBtn.Visible := True;
    LBtnRight := LExpandBtnW + LSearchMargin * 2;
  end
  else
  begin
    if Assigned(FExpandBtn) then
      FExpandBtn.Visible := False;
    LBtnRight := LSearchMargin;
  end;

  { 검색 박스 — 헤더 좌측 }
  if FShowSearch then
  begin
    if FSearchBox = nil then
    begin
      FSearchBox := TSearchBox.Create(Self);
      FSearchBox.Parent := Self;
      FSearchBox.PlaceholderKey := 'nav.filter_hint';
      FSearchBox.OnTextChanged := MapEvent(FSearchBox,
        procedure(ASender: TObject; const AText: string)
        begin
          DoSearchTextChanged(AText);
        end);
    end;

    var LSearchY := (FHeaderHeight - LSearchHeight) div 2;
    var LSearchRight := Width - LBtnRight - LSearchMargin;
    FSearchBox.SetBounds(LSearchMargin, LSearchY, LSearchRight - LSearchMargin, LSearchHeight);
    FSearchBox.Visible := True;
  end
  else
  begin
    if Assigned(FSearchBox) then
      FSearchBox.Visible := False;
  end;
end;

procedure TCustomTreeView.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader = AValue then
    Exit;
  FShowHeader := AValue;
  RecalcHeaderLayout;
  UpdateContentHeight;
  Invalidate;
end;

procedure TCustomTreeView.SetShowSearch(AValue: Boolean);
begin
  if FShowSearch = AValue then
    Exit;
  FShowSearch := AValue;
  RecalcHeaderLayout;
  Invalidate;
end;

procedure TCustomTreeView.SetShowStatusBar(AValue: Boolean);
begin
  if FShowStatusBar = AValue then
    Exit;
  FShowStatusBar := AValue;

  { 값만 바꾸고 끝내지 않는다 — 보이는 영역의 높이가 달라지므로 스크롤 범위까지 다시 잡아야 한다. }
  InvalidateTree;
end;

procedure TCustomTreeView.SetShowExpandCollapse(AValue: Boolean);
begin
  if FShowExpandCollapse = AValue then
    Exit;
  FShowExpandCollapse := AValue;
  RecalcHeaderLayout;
  Invalidate;
end;

procedure TCustomTreeView.SetExpandGlyphKind(AValue: TExpandGlyphKind);
begin
  if FExpandGlyphKind = AValue then
  begin
    Exit;
  end;

  FExpandGlyphKind := AValue;
  Invalidate;
end;

procedure TCustomTreeView.SetExpandGlyphGap(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FExpandGlyphGap = AValue then
  begin
    Exit;
  end;

  FExpandGlyphGap := AValue;
  Invalidate;
end;

procedure TCustomTreeView.SetExpandGlyphMargin(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FExpandGlyphMargin = AValue then
  begin
    Exit;
  end;

  FExpandGlyphMargin := AValue;
  Invalidate;
end;

procedure TCustomTreeView.SetExpandGlyphSize(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FExpandGlyphSize = AValue then
  begin
    Exit;
  end;

  FExpandGlyphSize := AValue;
  Invalidate;
end;

procedure TCustomTreeView.SetShowTreeLines(AValue: Boolean);
begin
  if FShowTreeLines = AValue then
  begin
    Exit;
  end;

  FShowTreeLines := AValue;
  Invalidate;
end;

procedure TCustomTreeView.SetSelectedIndex(AValue: Integer);
begin
  if FSelectedIndex = AValue then
  begin
    Exit;
  end;

  FSelectedIndex := AValue;

  { 주의: <b>고른 행은 보여야 한다.</b> 안의 글쇠 처리(<c>KeyDown</c>)와 접근성 길은 처음부터
    <c>FSelectedIndex := …; EnsureVisible; InvalidateTree;</c> 를 <b>손수</b> 나열하고 있었는데,
    프로퍼티는 필드에 그대로 쓰는 것이라 <b>바깥에서 세우면 아무 일도 일어나지 않았다</b>.
    이제 세 길이 같은 결과를 낸다.
    주의: <c>csLoading</c> 에서는 건너뛴다: 스트리밍 도중에는 행 높이·크기가 아직 정해지지 않았다.
    주의: 선택 이벤트는 쏘지 않는다 — 까닭은 프로퍼티 설명에. }
  if not (csLoading in ComponentState) then
  begin
    EnsureVisible(FSelectedIndex);
  end;

  InvalidateTree;
end;

procedure TCustomTreeView.SetShowCheckBoxes(AValue: Boolean);
begin
  if FShowCheckBoxes = AValue then
  begin
    Exit;
  end;

  FShowCheckBoxes := AValue;
  { 체크박스가 생기고 사라지면 행의 가로 폭이 달라진다 — 가로 스크롤 범위까지 다시 잰다. }
  InvalidateTree;
end;

procedure TCustomTreeView.SetMultiSelect(AValue: Boolean);
begin
  if FMultiSelect = AValue then
  begin
    Exit;
  end;

  FMultiSelect := AValue;

  var LNodes := GetDisplayNodes;
  if FMultiSelect then
  begin
    { 켤 때: 지금 선택돼 있던 한 행을 다중 선택 집합의 첫 원소로 옮긴다 —
      진실원본이 SelectedIndex 에서 Node.Selected 로 넘어가는 지점이다. }
    for var I := 0 to LNodes.Count - 1 do
    begin
      LNodes[I].Selected := I = FSelectedIndex;
    end;

    FSelAnchor := FSelectedIndex;
  end
  else
  begin
    { 끌 때: 선택 표시를 전부 지운다. 포커스 행(FSelectedIndex)은 그대로 두므로 화면상
      선택은 그 한 행으로 접힌다. }
    for var LNode in LNodes do
    begin
      LNode.Selected := False;
    end;

    FSelAnchor := -1;
  end;

  InvalidateTree;
end;

function TCustomTreeView.CheckBoxSpace: Integer;
begin
  if not FShowCheckBoxes then
  begin
    Exit(0);
  end;

  Result := MulDiv(TV_CHECK_SIZE + TV_CHECK_GAP, CurrentPPI, 96);
end;

function TCustomTreeView.CheckBoxRect(ANode: TTreeNode; AY, AH: Integer): TRect;
begin
  Result := TRect.Empty;
  if not FShowCheckBoxes then
  begin
    Exit;
  end;

  { PaintNode 의 LX(들여쓰기까지 반영한 행 콘텐츠 시작 X)와 같은 식. 확장 토글은 LX 왼쪽에
    있으므로 체크박스는 LX 부터 시작하고, 아이콘/텍스트가 그만큼 오른쪽으로 밀린다. }
  var LSize := MulDiv(TV_CHECK_SIZE, CurrentPPI, 96);
  var LX := TextLeftPx + ANode.Depth * FNodeIndent - ScrollLeft;

  Result := Rect(LX, AY + (AH - LSize) div 2, LX + LSize, AY + (AH - LSize) div 2 + LSize);
end;

function TCustomTreeView.NodeRect(ANode: TTreeNode): TRect;
begin
  Result := NodeRowRect(GetDisplayNodes.IndexOf(ANode));
end;

function TCustomTreeView.FindNode(const AText: string; AAfter: TTreeNode; AExact: Boolean): TTreeNode;
var
  LPassed: Boolean;

  function Search(ANodes: TTreeNodes): TTreeNode;
  begin
    for var I := 0 to ANodes.Count - 1 do
    begin
      var LNode := ANodes[I];
      if LPassed and (if AExact then SameText(LNode.Text, AText) else LNode.Text.StartsWith(AText, True)) then
      begin
        Exit(LNode);
      end;

      LPassed := LPassed or (LNode = AAfter);
      Result := Search(LNode.Children);
      if Assigned(Result) then
      begin
        Exit;
      end;
    end;

    Result := nil;
  end;

begin
  LPassed := not Assigned(AAfter);
  Result := Search(FRootNodes);
end;

procedure TCustomTreeView.SortNodes(const ACompare: TTreeNodeCompare);

  procedure SortLevel(ANodes: TTreeNodes);
  begin
    var LNodes: TArray<TTreeNode> := nil;
    SetLength(LNodes, ANodes.Count);
    for var I := 0 to ANodes.Count - 1 do
    begin
      LNodes[I] := ANodes[I];
    end;

    { 같은 것끼리는 원래 차례를 지킨다 — Index 로 가른다 }
    TArray.Sort<TTreeNode>(LNodes, TComparer<TTreeNode>.Construct(
      function(const ALeft, ARight: TTreeNode): Integer
      begin
        Result := if Assigned(ACompare) then ACompare(ALeft, ARight) else CompareText(ALeft.Text, ARight.Text);
        if Result = 0 then
        begin
          Result := ALeft.Index - ARight.Index;
        end;
      end));

    ANodes.BeginUpdate;
    try
      for var I := 0 to High(LNodes) do
      begin
        LNodes[I].Index := I;
      end;
    finally
      ANodes.EndUpdate;
    end;

    for var LNode in LNodes do
    begin
      SortLevel(LNode.Children);
    end;
  end;

begin
  SortLevel(FRootNodes);
  RebuildFlatFromCollection;
end;

function TCustomTreeView.RowCount: Integer;
begin
  Result := GetDisplayNodes.Count;
end;

function TCustomTreeView.GetTopNode: TTreeNode;
begin
  Result := NodeAtPos(0, EffectiveHeaderHeight);
end;

procedure TCustomTreeView.SetTopNode(AValue: TTreeNode);
begin
  var LRect := NodeRect(AValue);
  if not LRect.IsEmpty then
  begin
    ScrollTop := ScrollTop + LRect.Top - EffectiveHeaderHeight;
  end;
end;

function TCustomTreeView.NodeRowRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  var LNodes := GetDisplayNodes;
  if (AIndex < 0) or (AIndex >= LNodes.Count) then
  begin
    Exit;
  end;

  var LY := EffectiveHeaderHeight - ScrollTop;
  for var I := 0 to AIndex - 1 do
  begin
    Inc(LY, GetNodeHeight(LNodes[I]));
  end;

  Result := Rect(0, LY, Width, LY + GetNodeHeight(LNodes[AIndex]));
end;

function TCustomTreeView.NodeTextLeft(ANode: TTreeNode): Integer;
begin
  Result := TextLeftPx + ANode.Depth * FNodeIndent - ScrollLeft
    + CheckBoxSpace;

  { 아이콘이 그려지는 조건은 PaintNode 와 같다 — 비트맵·Images/IconName·잎 노드 DefaultLeafIcon. }
  if Assigned(NodeIconBitmap(ANode)) or
    (ItemIcon(FImagesLink.Images, ANode.ImageIndex, ANode.IconName) <> nil) or
    ((FDefaultLeafIcon <> '') and not GetNodeHasChildren(ANode)) then
  begin
    Inc(Result, MulDiv(TV_ICON_SIZE, CurrentPPI, 96) + MulDiv(TV_ICON_TEXT_GAP, CurrentPPI, 96));
  end;
end;

function TCustomTreeView.IsIndexSelected(AIndex: Integer): Boolean;
begin
  if not FMultiSelect then
  begin
    Exit(AIndex = FSelectedIndex);
  end;

  var LNodes := GetDisplayNodes;
  Result := (AIndex >= 0) and (AIndex < LNodes.Count) and LNodes[AIndex].Selected;
end;

procedure TCustomTreeView.SelectRange(AFrom, ATo: Integer);
begin
  var LNodes := GetDisplayNodes;
  if LNodes.Count = 0 then
  begin
    Exit;
  end;

  var LFrom := System.Math.Max(0, System.Math.Min(AFrom, ATo));
  var LTo := System.Math.Min(LNodes.Count - 1, System.Math.Max(AFrom, ATo));

  for var I := LFrom to LTo do
  begin
    LNodes[I].Selected := True;
  end;
end;

procedure TCustomTreeView.UpdateSelectionFromInput(AIndex: Integer; AShift: TShiftState);
begin
  var LNodes := GetDisplayNodes;
  if (AIndex < 0) or (AIndex >= LNodes.Count) then
  begin
    Exit;
  end;

  if not FMultiSelect then
  begin
    FSelectedIndex := AIndex;
    FSelAnchor := AIndex;
    Exit;
  end;

  if ssShift in AShift then
  begin
    { Shift: 앵커부터 여기까지. Ctrl 을 함께 눌렀으면 기존 선택을 남긴 채 더한다. }
    if not (ssCtrl in AShift) then
    begin
      ClearSelection;
    end;

    if FSelAnchor < 0 then
    begin
      FSelAnchor := AIndex;
    end;

    SelectRange(FSelAnchor, AIndex);
  end
  else
  if ssCtrl in AShift then
  begin
    { Ctrl: 이 행만 뒤집고 앵커를 여기로 옮긴다. }
    LNodes[AIndex].Selected := not LNodes[AIndex].Selected;
    FSelAnchor := AIndex;
  end
  else
  begin
    ClearSelection;
    LNodes[AIndex].Selected := True;
    FSelAnchor := AIndex;
  end;

  FSelectedIndex := AIndex;
  DoSelectionChange;
end;

procedure TCustomTreeView.ToggleNodeCheck(ANode: TTreeNode);
begin
  if not Assigned(ANode) then
  begin
    Exit;
  end;

  { 부분 체크(자식 일부만)에서 누르면 "전부 체크"로 간다 — 탐색기·설치 마법사의 통상 동작이다. }
  ANode.Checked := ANode.CheckState <> cgsChecked;

  { 조상은 자손 집계라 값 자체는 자동으로 맞지만, 화면은 다시 그려야 한다. }
  InvalidateTree;
  DoCheckClick(ANode);
end;

function TCustomTreeView.EffectiveExpandGlyphSize: Integer;
begin
  if FExpandGlyphSize > 0 then
  begin
    Exit(FExpandGlyphSize);
  end;

  Result := TV_TOGGLE_SIZE;
end;

function TCustomTreeView.EffectiveExpandGlyphMargin: Integer;
begin
  Result := if FExpandGlyphMargin > 0 then FExpandGlyphMargin else TV_TOGGLE_MARGIN;
end;

function TCustomTreeView.EffectiveExpandGlyphGap: Integer;
begin
  if FExpandGlyphGap > 0 then
  begin
    Exit(FExpandGlyphGap);
  end;

  Result := TV_TOGGLE_GAP;
end;

function TCustomTreeView.TextLeftPx: Integer;
begin
  { 주의: <b>토글이 들어갈 자리만큼은 <u>늘</u> 비운다.</b> <c>TV_TEXT_LEFT</c>(20) 로
    못박으면 <c>ExpandGlyphSize</c> 를 18 넘게 키울 때 루트(Depth 0) 토글의 왼쪽 끝이
    <b>음수로 넘어가 잘린다</b> — 토글은 <c>LX - 간격 - 크기</c> 에서 시작하기 때문이다.
    주의: <b>기본 크기에서는 20 이다</b>(12+2+2 = 16 &lt; 20).
    주의: <b>이 한 곳에서만</b> 잰다 — 그리기·히트 테스트·토글 영역·가로 폭 셈이 전부 이것을 쓴다.
      한 곳이라도 옛 상수를 쓰면 그린 자리와 누르는 자리가 갈린다. }
  var LNeeded := EffectiveExpandGlyphSize + EffectiveExpandGlyphGap + EffectiveExpandGlyphMargin;

  Result := MulDiv(System.Math.Max(TV_TEXT_LEFT, LNeeded), CurrentPPI, 96);
end;

function TCustomTreeView.ExpandGlyphBand(ANode: TTreeNode;
  out ALeft, ARight: Integer): Boolean;
begin
  ALeft := 0;
  ARight := 0;
  Result := Assigned(ANode) and IsExpandable(ANode);

  if not Result then
  begin
    Exit;
  end;

  { 주의: <c>PaintNode</c> 의 <c>LX</c> 와 같은 식이다 — 글자가 시작하는 자리에서 갭과 크기만큼
    왼쪽으로 물러난 칸이 토글이다. }
  var LX := TextLeftPx + ANode.Depth * FNodeIndent - ScrollLeft;

  ARight := LX - MulDiv(EffectiveExpandGlyphGap, CurrentPPI, 96);
  ALeft := ARight - MulDiv(EffectiveExpandGlyphSize, CurrentPPI, 96);
end;

procedure TCustomTreeView.DoExpandBtnClick(Sender: TObject);
begin
  { 버튼 아이콘으로 현재 상태 판단 — arrow-double-down = 확장 모드 }
  if Assigned(FExpandBtn) and (FExpandBtn.IconName = 'arrow-double-down') then
  begin
    ExpandAll;
    FExpandBtn.IconName := 'arrow-double-up';
    FExpandBtn.Hint := SLangDef('treeview.collapse_all', '모두 축소');
  end
  else
  begin
    CollapseAll;
    if Assigned(FExpandBtn) then
    begin
      FExpandBtn.IconName := 'arrow-double-down';
      FExpandBtn.Hint := SLangDef('treeview.expand_all', '모두 확장');
    end;
  end;
end;

procedure TCustomTreeView.DoSearchTextChanged(const AText: string);
begin
  SetFilterText(AText);
  if Assigned(FOnSearch) then
    FOnSearch(Self, AText);
end;

const
  EXPAND_MENU_PREFIX = 'TreeExpandMenu';

procedure TCustomTreeView.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);

  function AnyParentNode: Boolean;
  begin
    var LNodes := GetDisplayNodes;

    for var I := 0 to LNodes.Count - 1 do
    begin
      if GetNodeHasChildren(LNodes[I]) then
      begin
        Exit(True);
      end;
    end;

    Result := False;
  end;

  { 지난번에 넣은 것을 걷고 지금 상태로 다시 넣는다 — 앱의 메뉴에 덧붙이므로 우리 것만 이름으로 가린다 }
  procedure Refill(AMenu: TPopupMenu);
  begin
    for var I := AMenu.Items.Count - 1 downto 0 do
    begin
      if AMenu.Items[I].Name.StartsWith(EXPAND_MENU_PREFIX) then
      begin
        AMenu.Items.Delete(I);
      end;
    end;

    if not AnyParentNode then
    begin
      Exit;
    end;

    if AMenu.Items.Count > 0 then
    begin
      AMenu.AddSeparator.Name := EXPAND_MENU_PREFIX + 'Line';
    end;

    { 누른 자리의 노드 — 자식이 있으면 그 노드만 펼치거나 접는 항목 }
    var LNodes := GetDisplayNodes;
    var LRow := -1;

    if (AMousePos.X <> -1) or (AMousePos.Y <> -1) then
    begin
      LRow := GetNodeAt(AMousePos.Y);
    end;

    if (LRow >= 0) and (LRow < LNodes.Count) and GetNodeHasChildren(LNodes[LRow]) then
    begin
      var LNode := LNodes[LRow];
      var LCaption := if LNode.Expanded then SLangDef('tree.collapse', '접기') else SLangDef('tree.expand', '펼치기');

      AMenu.AddItem(LCaption,
        procedure(ASender: TObject)
        begin
          LNode.Expanded := not LNode.Expanded;
        end).Name := EXPAND_MENU_PREFIX + 'Node';
    end;

    AMenu.AddItem(SLangDef('tree.expand_all', '모두 펼치기'),
      procedure(ASender: TObject)
      begin
        ExpandAll;
      end).Name := EXPAND_MENU_PREFIX + 'All';

    AMenu.AddItem(SLangDef('tree.collapse_all', '모두 접기'),
      procedure(ASender: TObject)
      begin
        CollapseAll;
      end).Name := EXPAND_MENU_PREFIX + 'None';
  end;

  { 주의: 위쪽 컨트롤이 문맥 메뉴를 맡고 있으면 나서지 않는다 — 문맥 메뉴는 처리하지 않은 컨트롤에서 부모로
    올라가는 것이 관례라, 패널이나 폼이 제 메뉴를 띄우는 앱(IDE 의 도킹 패널)에서 트리가 먼저 띄우면 그 메뉴가
    가려진다. 그런 앱은 제 메뉴에 펼치기 항목을 직접 넣거나 트리의 PopupMenu 를 쓴다. }
  function AncestorHasMenu: Boolean;
  begin
    var LParent := Parent;

    while LParent <> nil do
    begin
      if LParent is TCustomWinControl then
      begin
        if (TCustomWinControl(LParent).PopupMenu <> nil) or Assigned(TCustomWinControl(LParent).OnContextPopup) then
        begin
          Exit(True);
        end;
      end
      else
      if LParent is TCustomWinForm then
      begin
        if Assigned(TCustomWinForm(LParent).OnContextPopup) then
        begin
          Exit(True);
        end;
      end;

      LParent := LParent.Parent;
    end;

    Result := False;
  end;

begin
  var LOwnMenu: TPopupMenu := nil;

  if not (csDesigning in ComponentState) then
  begin
    if PopupMenu is TPopupMenu then
    begin
      { 앱의 메뉴: 켜져 있으면 덧붙이고, 꺼져 있으면 전에 넣은 것을 걷는다 }
      if FExpandMenu then
      begin
        Refill(TPopupMenu(PopupMenu));
      end
      else
      begin
        for var I := TPopupMenu(PopupMenu).Items.Count - 1 downto 0 do
        begin
          if TPopupMenu(PopupMenu).Items[I].Name.StartsWith(EXPAND_MENU_PREFIX) then
          begin
            TPopupMenu(PopupMenu).Items.Delete(I);
          end;
        end;
      end;
    end
    else
    if (PopupMenu = nil) and FExpandMenu and not AncestorHasMenu then
    begin
      if FExpandMenuOwn = nil then
      begin
        FExpandMenuOwn := TPopupMenu.Create(nil);
      end;

      LOwnMenu := TPopupMenu(FExpandMenuOwn);
      Refill(LOwnMenu);
    end;
  end;

  { OnContextPopup, 그리고 PopupMenu 가 있으면 그것 }
  inherited DoContextPopup(AMousePos, AHandled);

  if FreedInEvent then
  begin
    Exit;
  end;

  if not AHandled and (LOwnMenu <> nil) and (LOwnMenu.Items.Count > 0) then
  begin
    AHandled := PopupContextMenu(Self, LOwnMenu, AMousePos);
  end;
end;

procedure TCustomTreeView.FullExpand;
begin
  ExpandAll;
end;

procedure TCustomTreeView.FullCollapse;
begin
  CollapseAll;
end;

procedure TCustomTreeView.ExpandAll;
  procedure ExpandNode(ANode: TTreeNode);
  begin
    ANode.Expanded := True;
    for var I := 0 to ANode.Children.Count - 1 do
      ExpandNode(ANode.Children[I]);
  end;
begin
  { 주의: 노드마다 Expanded 가 Changed(True) 로 표시 목록을 통째로 다시 만들면 노드 2만 개를
    펼치는 데 62초가 걸린다. 끝에서 한 번만 만든다. 노드를 지우지 않으므로 미루는
    동안 FFlatNodes 에 해제된 포인터가 남을 일은 없다. }
  Inc(FFlatRebuildLock);
  try
    for var I := 0 to FRootNodes.Count - 1 do
    begin
      ExpandNode(FRootNodes[I]);
    end;
  finally
    Dec(FFlatRebuildLock);
  end;

  BuildFlatList;
  Invalidate;
end;

procedure TCustomTreeView.CollapseAll;
  procedure CollapseNode(ANode: TTreeNode);
  begin
    ANode.Expanded := False;
    for var I := 0 to ANode.Children.Count - 1 do
      CollapseNode(ANode.Children[I]);
  end;
begin
  // ExpandAll 과 같은 이유로 끝에서 한 번만 다시 만든다.
  Inc(FFlatRebuildLock);
  try
    for var I := 0 to FRootNodes.Count - 1 do
    begin
      CollapseNode(FRootNodes[I]);
    end;
  finally
    Dec(FFlatRebuildLock);
  end;

  FSelectedIndex := -1;
  BuildFlatList;
  Invalidate;
end;

function TCustomTreeView.AddNode(const AText, ASubText: string): TTreeNode;
begin
  Result := FRootNodes.Add(AText, ASubText);
end;

procedure TCustomTreeView.BeginNodeEdit(ANode: TTreeNode);
begin
  if not FAllowNodeEdit or not Assigned(ANode) then
  begin
    Exit;
  end;

  var LIndex := GetDisplayNodes.IndexOf(ANode);
  if LIndex < 0 then
  begin
    Exit;
  end;

  { 진행 중인 편집이 있으면 먼저 확정한다(두 개가 동시에 뜨지 않게). }
  EndNodeEdit(True);

  if FNodeEditor = nil then
  begin
    FNodeEditor := TEdit.Create(Self);
    FNodeEditor.Parent := Self;          // Parent 를 가장 먼저 — 핸들이 필요한 호출이 뒤따른다
    FNodeEditor.Standalone := False;     // 테두리 없음 + 좁은 패딩(셀 안에 들어가는 모양)
    FNodeEditor.ShowClearButton := False;
    { 주의: Enter·Esc 를 편집기가 직접 받는다 — 기본([])이면 VCL 이 두 키를 폼의 CM_DIALOGKEY 로 먼저
      보내, 폼 어딘가의 컨트롤이 그것을 가져가면 NodeEditorKeyDown 에 닿지 않는다(숨은 판의
      TGrid 가 Enter 를 삼키면 이름 바꾸기가 확정되지 않는다). }
    FNodeEditor.SpecialKeys := [eskReturn, eskEscape];
    FNodeEditor.OnExit := NodeEditorExit;
    FNodeEditor.OnKeyDown := NodeEditorKeyDown;
  end;

  var LRow := NodeRowRect(LIndex);
  var LLeft := NodeTextLeft(ANode);
  if LLeft >= Width then
  begin
    Exit;
  end;

  FEditNode := ANode;
  FNodeEditor.Text := ANode.Text;
  FNodeEditor.SetBounds(LLeft, LRow.Top, System.Math.Max(MulDiv(40, CurrentPPI, 96), Width - LLeft - MulDiv(4, CurrentPPI, 96)), LRow.Height);
  FNodeEditor.Visible := True;
  FNodeEditor.SetFocus;
  FNodeEditor.SelectAll;
end;

function TCustomTreeView.StandsFor: TCommonControlKind;
begin
  Result := cckTreeView;
end;

procedure TCustomTreeView.DefaultHandler(var AMessage);
begin
  if (TMessage(AMessage).Msg <> TVM_EDITLABELW) and (TMessage(AMessage).Msg <> TVM_EDITLABELA) then
  begin
    inherited DefaultHandler(AMessage);
    Exit;
  end;

  TMessage(AMessage).Result := 0;
  { 보낸 값이 노드인지 모르므로 읽지 않는다 — 화면 목록의 노드들과 주소만 견준다(IndexOf 는 Equals 를 부른다) }
  for var LNode in GetDisplayNodes do
  begin
    if NativeInt(Pointer(LNode)) = TMessage(AMessage).LParam then
    begin
      BeginNodeEdit(LNode);
      if IsEditing and (FEditNode = LNode) then
        TMessage(AMessage).Result := FNodeEditor.Handle;
      Break;
    end;
  end;
end;

function TCustomTreeView.IsEditing: Boolean;
begin
  Result := Assigned(FEditNode);
end;

procedure TCustomTreeView.EndNodeEdit(AAccept: Boolean);
begin
  if not Assigned(FEditNode) then
  begin
    Exit;
  end;

  { 주의: 재진입 방지 — OnExit 가 EndNodeEdit 을 다시 부르는 경로가 있다(Visible:=False 가
    포커스를 옮기면서). 대상을 먼저 떼어 낸다. }
  var LNode := FEditNode;
  FEditNode := nil;

  var LNewText := '';
  if Assigned(FNodeEditor) then
  begin
    LNewText := FNodeEditor.Text;
    FNodeEditor.Visible := False;
  end;

  if AAccept and (LNewText <> LNode.Text) then
  begin
    LNode.Text := LNewText;
    InvalidateTree;

    if Assigned(FOnNodeEdited) then
    begin
      FOnNodeEdited(LNode);
    end;
  end;

  { 주의: 확정이든 취소든 <b>한 번은</b> 알린다 — 임시 노드로 새 항목을 만드는 쪽은 여기서 치운다. }
  DoNodeEditEnd(LNode, AAccept);

  if CanFocus then
  begin
    SetFocus;
  end;
end;

function TCustomTreeView.FinishEdit: Boolean;
begin
  EndNodeEdit(True);
  Result := inherited FinishEdit;
end;

procedure TCustomTreeView.NodeEditorExit(Sender: TObject);
begin
  EndNodeEdit(True);
end;

procedure TCustomTreeView.NodeEditorKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
    begin
      AKey := 0;
      EndNodeEdit(True);
    end;

    VK_ESCAPE:
    begin
      AKey := 0;
      EndNodeEdit(False);
    end;
  end;
end;

procedure TCustomTreeView.CheckAll(AValue: Boolean);
begin
  for var I := 0 to FRootNodes.Count - 1 do
  begin
    FRootNodes[I].Checked := AValue;
  end;

  InvalidateTree;
end;

function TCustomTreeView.CheckedNodes: TArray<TTreeNode>;
var
  LResult: TList<TTreeNode>;

  procedure Collect(ANodes: TTreeNodes);
  begin
    for var LNode in ANodes do
    begin
      if LNode.CheckState = cgsChecked then
      begin
        LResult.Add(LNode);
      end;

      Collect(LNode.Children);
    end;
  end;

begin
  LResult := TList<TTreeNode>.Create;
  try
    Collect(FRootNodes);
    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

procedure TCustomTreeView.ClearSelection;

  procedure ClearIn(ANodes: TTreeNodes);
  begin
    for var LNode in ANodes do
    begin
      LNode.Selected := False;
      ClearIn(LNode.Children);
    end;
  end;

begin
  { 주의: 표시 목록이 아니라 트리 <b>전체</b>를 훑는다 — 표시 목록에는 펼쳐진 노드만 들어 있어,
    접힌 자손에 남은 선택을 놓치면 다시 펼쳤을 때 유령 선택으로 되살아난다. }
  ClearIn(FRootNodes);
end;

procedure TCustomTreeView.SelectAll;
begin
  if not FMultiSelect then
  begin
    Exit;
  end;

  var LNodes := GetDisplayNodes;
  if LNodes.Count = 0 then
  begin
    Exit;
  end;

  for var LNode in LNodes do
  begin
    LNode.Selected := True;
  end;

  FSelAnchor := 0;
  InvalidateTree;
  DoSelectionChange;
end;

function TCustomTreeView.SelectedNodes: TArray<TTreeNode>;
begin
  var LNodes := GetDisplayNodes;

  if not FMultiSelect then
  begin
    var LNode := GetSelectedNode;
    if Assigned(LNode) then
    begin
      Exit(TArray<TTreeNode>.Create(LNode));
    end;

    Exit(nil);
  end;

  var LResult := TList<TTreeNode>.Create;
  try
    for var LNode in LNodes do
    begin
      if LNode.Selected then
      begin
        LResult.Add(LNode);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

procedure TCustomTreeView.Clear;
begin
  // FRootNodes.Clear 가 아래에서 노드 객체를 해제한다 — FAnimNode 가 그 자손을 가리키는 채로
  // 남으면 dangling 참조가 된다. 먼저 애니를 안전하게 정지해 참조를 끊는다.
  StopAnimIfActive;

  FSelectedIndex := -1;
  FSelAnchor := -1;
  FHoverIndex := -1;
  ChangeHotPart(NO_PART);
  FDragNode := nil;   // FFlatNodes 원소 약참조 — dangling 방지
  FOutNode := nil;

  // flat/filtered 목록의 원소는 루트의 자손 노드를 참조한다 — 루트를 해제하기 전에 먼저 비운다.
  FFilteredNodes.Clear;
  FFlatNodes.Clear;
  FFilterText := '';
  FRootNodes.Clear;

  UpdateContentHeight;
  Invalidate;
end;

procedure TCustomTreeView.SelectNode(ANode: TTreeNode);
begin
  if not Assigned(ANode) then
  begin
    Exit;
  end;

  var LIndex := GetDisplayNodes.IndexOf(ANode);
  if LIndex < 0 then
  begin
    Exit;
  end;

  FSelectedIndex := LIndex;
  { 다중 선택 모드에서는 진실원본이 Node.Selected 다 — 여기서도 맞춰 주지 않으면
    "코드로 선택했는데 화면은 그대로"가 된다. 프로그램적 선택이므로 집합은 이 하나로 접는다. }
  if FMultiSelect then
  begin
    ClearSelection;
    ANode.Selected := True;
    FSelAnchor := LIndex;
  end;

  EnsureVisible(LIndex);
  InvalidateTree;
end;

{$REGION 'TCustomTreeView — JSON 직렬화'}

{ 노드 하나를 JSON 객체에 쓴다(자식은 재귀). }
procedure TreeWriteNode(ANode: TTreeNode; ATarget: TJsonObject);
begin
  ATarget.S['text'] := ANode.Text;

  // 기본값인 항목은 쓰지 않는다 — JSON 이 짧아지고, 나중에 필드를 늘려도 하위 호환이 쉽다.
  if ANode.SubText <> '' then
  begin
    ATarget.S['subText'] := ANode.SubText;
  end;

  if ANode.IconName <> '' then
  begin
    ATarget.S['iconName'] := ANode.IconName;
  end;

  if ANode.ImageIndex >= 0 then
  begin
    ATarget.I['imageIndex'] := ANode.ImageIndex;
  end;

  if ANode.Expanded then
  begin
    ATarget.B['expanded'] := True;
  end;

  if ANode.Tag <> 0 then
  begin
    ATarget.L['tag'] := ANode.Tag;
  end;

  { 체크는 잎에서만 쓴다 — 부모의 Checked 는 자손 집계라 다시 읽으면 자식들로부터 그대로
    복원된다(같은 값을 두 번 저장하지 않는다). }
  if not ANode.HasChildren and ANode.Checked then
  begin
    ATarget.B['checked'] := True;
  end;

  if ANode.HasChildren then
  begin
    var LChildren := ATarget.A['children'];
    for var I := 0 to ANode.Children.Count - 1 do
    begin
      // AddObject 가 만든 객체는 배열이 소유한다 — 여기서 Free 하지 않는다.
      TreeWriteNode(ANode.Children[I], LChildren.AddObject);
    end;
  end;
end;

{ JSON 객체에서 노드를 <paramref name="ATarget"/> 에 만든다(자식은 재귀).
  주의: 깊이 인자가 없다 — Depth 는 부모 사슬로 계산한다. }
function TreeReadNode(ASource: TJsonObject; ATarget: TTreeNodes): TTreeNode;
begin
  if not Assigned(ASource) then
  begin
    raise ETreeViewError.Create(SRes(@STreeViewJsonNodeEmpty));
  end;

  Result := ATarget.Add(ASource.S['text'], ASource.S['subText']);

  Result.IconName := ASource.S['iconName'];
  Result.Expanded := ASource.B['expanded'];
  Result.Tag := NativeInt(ASource.L['tag']);
  Result.Checked := ASource.B['checked'];

  // ImageIndex 기본값은 -1(미지정)이다. 0 으로 두면 이미지 리스트를 붙이는 순간 모든 노드가
  // 첫 아이콘으로 바뀐다 — 키가 없을 때 I[] 가 0 을 돌려주므로 존재 여부를 먼저 본다.
  if ASource.Contains('imageIndex') then
  begin
    Result.ImageIndex := ASource.I['imageIndex'];
  end
  else
  begin
    Result.ImageIndex := -1;
  end;

  if ASource.Contains('children') then
  begin
    var LChildren := ASource.A['children'];
    for var I := 0 to LChildren.Count - 1 do
    begin
      TreeReadNode(LChildren.O[I], Result.Children);
    end;
  end;
end;

function TCustomTreeView.SaveToJson: string;
begin
  var LRoot := TJsonArray.Create;
  try
    for var I := 0 to FRootNodes.Count - 1 do
    begin
      TreeWriteNode(FRootNodes[I], LRoot.AddObject);
    end;

    Result := LRoot.ToJSON(False);   // Compact=False — 사람이 읽고 손볼 수 있게
  finally
    LRoot.Free;
  end;
end;

procedure TCustomTreeView.LoadFromJson(const AJson: string);
var
  LValue: TJsonBaseObject;
begin
  // System.Json 은 파싱 실패 시 EJsonException 을 던진다 — 트리 도메인 예외로 감싼다.
  try
    LValue := TJsonBaseObject.Parse(AJson);
  except
    on E: EJsonException do
    begin
      raise ETreeViewError.Create(SRes(@STreeViewJsonParseFailed, [E.Message]));
    end;
  end;

  if not Assigned(LValue) then
  begin
    raise ETreeViewError.Create(SRes(@STreeViewJsonParseFailedGeneric));
  end;

  try
    if not (LValue is TJsonArray) then
    begin
      raise ETreeViewError.Create(SRes(@STreeViewJsonRootNotArray));
    end;

    { 주의: 기존 노드를 먼저 지운다. Clear 는 선택·호버·필터까지 초기화하므로, 남아 있던
      인덱스가 새 트리의 엉뚱한 노드를 가리키는 사고를 막는다. }
    Clear;

    var LArray := TJsonArray(LValue);
    for var I := 0 to LArray.Count - 1 do
    begin
      TreeReadNode(LArray.O[I], FRootNodes);
    end;
  finally
    LValue.Free;
  end;

  BuildFlatList;
  UpdateContentHeight;
  InvalidateTree;
end;

procedure TCustomTreeView.SaveToFile(const AFileName: string);
begin
  TFile.WriteAllText(AFileName, SaveToJson, TEncoding.UTF8);
end;

procedure TCustomTreeView.LoadFromFile(const AFileName: string);
begin
  if not TFile.Exists(AFileName) then
  begin
    raise ETreeViewError.Create(SRes(@STreeViewJsonFileNotFound, [AFileName]));
  end;

  LoadFromJson(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

{$ENDREGION}

{$REGION 'TCustomTreeView — 노드 이동'}

{ ANode 의 부모. 주의: 노드가 스스로 안다(컬렉션의 주인) — 트리를 훑지 않는다.
  ANodes 인자는 호출부 호환을 위해 남겨 두었을 뿐 쓰이지 않는다. }
function TreeFindParent(ANodes: TTreeNodes; ANode: TTreeNode): TTreeNode;
begin
  if Assigned(ANode) then
  begin
    Result := ANode.Parent;
  end
  else
  begin
    Result := nil;
  end;
end;

{ ANode 가 APossibleAncestor 의 후손인지. 자기 자신도 True 로 본다(이동 금지 대상이므로). }
function TreeIsDescendant(ANode, APossibleAncestor: TTreeNode): Boolean;
begin
  if (ANode = nil) or (APossibleAncestor = nil) then
  begin
    Exit(False);
  end;

  if ANode = APossibleAncestor then
  begin
    Exit(True);
  end;

  for var I := 0 to APossibleAncestor.Children.Count - 1 do
  begin
    if TreeIsDescendant(ANode, APossibleAncestor.Children[I]) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomTreeView.MoveNode(ANode, ANewParent: TTreeNode; AIndex: Integer): Boolean;
begin
  Result := False;

  if not Assigned(ANode) then
  begin
    Exit;
  end;

  { 주의: 자기 자신이나 후손으로는 옮길 수 없다. 허용하면 트리에서 떨어져 나온 고리가 생겨
    순회가 무한 루프에 빠지고, OwnsObjects 리스트가 같은 노드를 두 번 해제한다. }
  if TreeIsDescendant(ANewParent, ANode) then
  begin
    Exit;
  end;

  var LNewList: TTreeNodes;
  if Assigned(ANewParent) then
  begin
    LNewList := ANewParent.Children;
  end
  else
  begin
    LNewList := FRootNodes;
  end;

  { 주의: TCollectionItem 은 Collection 을 바꾸면 그대로 옮겨 간다 — 빼낸 뒤 넣는 2단계가
    아니라서 중간에 주인 없는 노드가 생기지 않는다. 깊이 재도장도 필요 없다(계산값). }
  ANode.Collection := LNewList;

  var LTarget := AIndex;
  if (LTarget < 0) or (LTarget >= LNewList.Count) then
  begin
    LTarget := LNewList.Count - 1;
  end;

  ANode.Index := LTarget;

  BuildFlatList;
  UpdateContentHeight;
  InvalidateTree;

  Result := True;
end;

{$ENDREGION}

procedure TCustomTreeView.InvalidateTree;
var
  LR: TRect;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  UpdateContentHeight;
  if HandleAllocated then
  begin
    LR := Rect(0, EffectiveHeaderHeight, Width, Height);
    Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
  end;
end;

procedure TCustomTreeView.EnsureVisible(AIndex: Integer);
var
  LNodes: TList<TTreeNode>;
  LY, LH: Integer;
  LVisibleH: Integer;
begin
  LNodes := GetDisplayNodes;
  if (AIndex < 0) or (AIndex >= LNodes.Count) then
    Exit;

  LY := 0;
  for var I := 0 to AIndex - 1 do
    Inc(LY, GetNodeHeight(LNodes[I]));

  LH := GetNodeHeight(LNodes[AIndex]);
  LVisibleH := Height - EffectiveHeaderHeight - EffectiveStatusHeight;

  { 주의: 아직 자리를 받지 못한 트리(높이 0 — 코드로 만들어 정렬 전에 노드를 고른 경우)에서는 굴리지
    않는다. 보이는 높이가 0 이면 첫 노드를 골라도 「아래로 벗어났다」로 읽혀 그 높이만큼 내려가고,
    나중에 자리를 받아도 되돌아오지 않아 뿌리 노드가 화면 위로 숨는다. }
  if LVisibleH <= 0 then
  begin
    Exit;
  end;

  if LY < ScrollTop then
    ScrollTop := LY
  else
  if LY + LH > ScrollTop + LVisibleH then
    ScrollTop := LY + LH - LVisibleH;

  if ScrollTop < 0 then
    ScrollTop := 0;
end;

{ ---- Filter ---- }

procedure TCustomTreeView.SetFilterText(const AValue: string);
begin
  FFilterText := AValue;
  DoFilterChanged;
end;

procedure TCustomTreeView.ClearFilter;
begin
  // 표시 목록이 FFilteredNodes ↔ FFlatNodes 로 전환되면 애니가 저장해둔 블록 좌표가 무효화된다.
  StopAnimIfActive;

  FFilterText := '';
  FFilteredNodes.Clear;
  ScrollTop := 0;
  Invalidate;
end;

procedure TCustomTreeView.DoFilterChanged;
begin
  // 표시 목록이 재구성되면 애니가 저장해둔 블록 좌표가 무효화된다.
  StopAnimIfActive;

  { 필터 <b>문자열이 바뀐</b> 경우에만 스크롤·선택을 처음으로 되돌린다. 트리 구조가 바뀌어
    필터를 다시 거는 경우(BuildFlatList)에는 여기로 오지 않고 ApplyFilter 만 부른다 —
    노드를 하나 펼쳤다고 스크롤이 맨 위로 튀면 안 된다. }
  ScrollTop := 0;
  FSelectedIndex := -1;

  ApplyFilter;

  UpdateStatusText;
  Invalidate;
end;

procedure TCustomTreeView.ApplyFilter;
begin
  { 기본 필터 적용 }
  FFilteredNodes.Clear;
  if FFilterText <> '' then
  begin
    var LFilter := FFilterText.ToLower;
    { O(1) 중복 검사 — FFilteredNodes.Contains 는 O(n) }
    var LVisited := TDictionary<TTreeNode, Boolean>.Create;
    try
      for var I := 0 to FFlatNodes.Count - 1 do
      begin
        var LNode := FFlatNodes[I];
        if MatchesFilter(LNode, LFilter) then
        begin
          { 정확한 조상 경로 수집:
            flat list를 역방향으로 탐색하며 depth가 한 단계씩 줄어드는 노드만 포함.
            무관한 같은-depth 형제·사촌 노드를 잘못 포함하던 기존 버그 수정. }
          var LAncestors: TArray<TTreeNode>;
          SetLength(LAncestors, LNode.Depth);
          var LTargetDepth := LNode.Depth - 1;
          var LJ := I - 1;
          while (LJ >= 0) and (LTargetDepth >= 0) do
          begin
            if FFlatNodes[LJ].Depth = LTargetDepth then
            begin
              LAncestors[LTargetDepth] := FFlatNodes[LJ];
              Dec(LTargetDepth);
            end;
            Dec(LJ);
          end;

          { 조상을 루트부터 순서대로 추가 }
          for var K := 0 to High(LAncestors) do
          begin
            var LAncestor := LAncestors[K];
            if Assigned(LAncestor) and not LVisited.ContainsKey(LAncestor) then
            begin
              LVisited.Add(LAncestor, True);
              FFilteredNodes.Add(LAncestor);
            end;
          end;

          { 매칭 노드 추가 }
          if not LVisited.ContainsKey(LNode) then
          begin
            LVisited.Add(LNode, True);
            FFilteredNodes.Add(LNode);
          end;
        end;
      end;
    finally
      LVisited.Free;
    end;
  end;
end;

function TCustomTreeView.MatchesFilter(ANode: TTreeNode; const AFilter: string): Boolean;
begin
  Result := ANode.Text.ToLower.Contains(AFilter);

  { 한글이 든 필터는 초성('ㅍㅇ')·조합 중인 글자('설저')로도 찾는다. 영문·숫자뿐인 필터는 종전 그대로(부분 문자열)다. }
  if not Result and ContainsHangul(AFilter) then
  begin
    Result := HangulMatch(ANode.Text, AFilter);
  end;
end;

function TCustomTreeView.NodeBadgeWidth(AD2D: TD2DCanvas; ANode: TTreeNode): Integer;
begin
  Result := 0;
  if ANode.Badge = '' then
  begin
    Exit;
  end;

  var LBadgeH := MulDiv(TV_BADGE_H, CurrentPPI, 96);
  Result := System.Math.Max(LBadgeH, AD2D.TextWidth(ANode.Badge) + MulDiv(TV_BADGE_PAD, CurrentPPI, 96) * 2);
end;

function TCustomTreeView.NodeIconBitmap(ANode: TTreeNode): ID2D1Bitmap;
begin
  Result := nil;
end;

procedure TCustomTreeView.PaintNodeBadge(AD2D: TD2DCanvas; ANode: TTreeNode; const ARect: TRect;
  ATextColor: TColor);
begin
  AD2D.FillRoundRect(ARect, ARect.Height div 2, Theme('text.secondary'), 0.22);
  AD2D.DrawTextRect(ARect, ANode.Badge, taCenter, ATextColor, 1.0, 0);
end;

function TCustomTreeView.NodeTextColor(ANode: TTreeNode; ASelected, AHover: Boolean): TColor;
begin
  { Paint 진입 때 한 번 해석해 둔 본문 색 — 파생이 재정의하지 않으면 모든 줄이 이 색이다. }
  Result := FPaintNodeFg;
end;

procedure TCustomTreeView.DoNodeEditEnd(ANode: TTreeNode; AAccepted: Boolean);
begin
  { 베이스는 할 일이 없다 — 파생을 위한 자리다. }
end;

{ ---- Virtual Event Hooks ---- }

procedure TCustomTreeView.DoNodeClick(ANode: TTreeNode);
begin
  { 서브클래스 오버라이드 }
end;

procedure TCustomTreeView.DoNodeCollapse(ANode: TTreeNode);
begin
  { 서브클래스 오버라이드 }
end;

procedure TCustomTreeView.DoNodeContextMenu(ANode: TTreeNode; AX, AY: Integer);
begin
  if Assigned(FOnNodeContextMenu) then
    FOnNodeContextMenu(ANode, AX, AY);
end;

procedure TCustomTreeView.DoNodeDblClick(ANode: TTreeNode);
begin
  { 기본: 확장/축소 토글 }
  if IsExpandable(ANode) then
  begin
    ANode.Expanded := not ANode.Expanded;
    if ANode.Expanded then
      DoNodeExpand(ANode)
    else
      DoNodeCollapse(ANode);
    BuildFlatList;
    InvalidateTree;
  end;

  if Assigned(FOnNodeDblClick) then
    FOnNodeDblClick(ANode);
end;

procedure TCustomTreeView.DoNodeDelete(ANode: TTreeNode);
begin
  if Assigned(FOnNodeDelete) then
  begin
    FOnNodeDelete(ANode);
  end;
end;

procedure TCustomTreeView.DoNodeSelect(ANode: TTreeNode);
begin
  { 사용자 조작으로 선택이 바뀔 때 발생. 프로그램적 선택(SelectNode)에서는 호출하지 않는다. }
  if Assigned(FOnNodeSelected) then
  begin
    FOnNodeSelected(ANode);
  end;
end;

procedure TCustomTreeView.DoCheckClick(ANode: TTreeNode);
begin
  if Assigned(FOnCheckClick) then
  begin
    FOnCheckClick(ANode);
  end;
end;

procedure TCustomTreeView.DoSelectionChange;
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  if Assigned(FOnSelectionChange) then
  begin
    FOnSelectionChange(Self);
  end;
end;

function TCustomTreeView.CanDragReorder: Boolean;
begin
  { 필터 중에는 표시가 부분집합이라 놓을 자리의 뜻이 정해지지 않는다. }
  Result := FAllowDragReorder and (FFilterText = '');
end;

function TCustomTreeView.DoNodeCanDrop(ADragNode, ANewParent: TTreeNode;
  AIndex: Integer): Boolean;
begin
  { 훅이 없으면 언제나 받는다 — 기존 동작이 그대로 남아야 한다. }
  Result := True;

  if Assigned(FOnNodeCanDrop) then
  begin
    FOnNodeCanDrop(ADragNode, ANewParent, AIndex, Result);
  end;
end;

procedure TCustomTreeView.DoNodeDrop(ADragNode: TTreeNode; ADropIndex: Integer);
begin
  { 기본 동작으로 노드를 옮긴다. 원치 않으면 AllowDragReorder 를 끄거나 오버라이드한다. }
  if not CanDragReorder then
  begin
    Exit;
  end;

  if not Assigned(ADragNode) then
  begin
    Exit;
  end;

  var LNodes := GetDisplayNodes;
  if (ADropIndex < 0) or (ADropIndex > LNodes.Count) then
  begin
    Exit;
  end;

  { 놓인 자리의 노드를 기준으로 <b>같은 부모의 형제</b>로 넣는다.
    "자식으로 넣기"는 부모 판정이 모호해(가장자리 몇 px 인지) 오조작이 잦다 —
    형제 재배치만 기본으로 두고, 부모 변경이 필요하면 MoveNode 를 직접 부른다. }
  var LTargetNode: TTreeNode := nil;
  if ADropIndex < LNodes.Count then
  begin
    LTargetNode := LNodes[ADropIndex];
  end
  else
  if LNodes.Count > 0 then
  begin
    LTargetNode := LNodes[LNodes.Count - 1];
  end;

  if not Assigned(LTargetNode) then
  begin
    Exit;
  end;

  if LTargetNode = ADragNode then
  begin
    Exit;   // 제자리 — 아무 일도 하지 않는다
  end;

  var LNewParent := TreeFindParent(FRootNodes, LTargetNode);

  var LSiblings: TTreeNodes;
  if Assigned(LNewParent) then
  begin
    LSiblings := LNewParent.Children;
  end
  else
  begin
    LSiblings := FRootNodes;
  end;

  var LIndex := LSiblings.IndexOf(LTargetNode);

  { 같은 목록 안에서 아래로 옮길 때는 자기 자신이 빠지면서 인덱스가 하나 당겨진다. }
  var LOldIndex := LSiblings.IndexOf(ADragNode);
  if (LOldIndex >= 0) and (LOldIndex < LIndex) then
  begin
    Dec(LIndex);
  end;

  { 주의: 옮기기 <b>전에</b> 묻는다 — 옮겨 놓고 사후에 되돌리면 한 프레임 동안 잘못된
    배치가 화면에 남는다. 훅이 없으면 True 다. }
  if not DoNodeCanDrop(ADragNode, LNewParent, LIndex) then
  begin
    Exit;
  end;

  MoveNode(ADragNode, LNewParent, LIndex);

  if Assigned(FOnNodeMoved) then
  begin
    FOnNodeMoved(ADragNode);
  end;
end;

procedure TCustomTreeView.DoNodeExpand(ANode: TTreeNode);
begin
  { 서브클래스 오버라이드: 지연 로딩 등 }
  if Assigned(FOnNodeExpand) then
    FOnNodeExpand(ANode);
end;

{ ---- Mouse ---- }

procedure TCustomTreeView.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
var
  LIndex: Integer;
  LNode: TTreeNode;
  LNodes: TList<TTreeNode>;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  var LPrevSel := FSelectedIndex;   // 좌클릭 선택 변경 시 OnNodeSelected 발화용 스냅샷
  FPressedOffNode := True;

  if IsScrollDragging or IsScrollBarHit(AX, AY) then
    Exit;

  if CanFocus and not Focused then
    SetFocus;

  if AY < EffectiveHeaderHeight then
    Exit;

  // reveal 애니 진행 중엔 본문 히트를 무시한다 — 표시 목록은 최종(펼침) 배치 기준인 반면 화면상
  // 행 위치는 클립/오프셋으로 임시 표시 중이라 좌표가 어긋난다. 애니는 짧게(200ms) 끝난다.
  if FAnimNode <> nil then
  begin
    Exit;
  end;

  LIndex := GetNodeAt(AY);

  { 우클릭: 컨텍스트 메뉴 }
  if AButton = mbRight then
  begin
    if LIndex >= 0 then
    begin
      { 주의: 이미 선택 집합 안에 있는 노드를 우클릭한 것이면 선택을 <b>건드리지 않는다</b> —
        여러 개를 골라 두고 컨텍스트 메뉴를 여는 것이 다중 선택의 주 용도인데, 여기서
        단일 선택으로 접으면 고른 것이 눈앞에서 사라진다. 밖을 눌렀을 때만 그 행 하나로 만든다. }
      if FMultiSelect and IsIndexSelected(LIndex) then
      begin
        FSelectedIndex := LIndex;
      end
      else
      begin
        UpdateSelectionFromInput(LIndex, []);
      end;

      InvalidateTree;
    end;

    var LPt := ClientToScreen(Point(AX, AY));
    LNodes := GetDisplayNodes;
    if (LIndex >= 0) and (LIndex < LNodes.Count) then
      DoNodeContextMenu(LNodes[LIndex], LPt.X, LPt.Y)
    else
      DoNodeContextMenu(nil, LPt.X, LPt.Y);
    Exit;
  end;

  if LIndex < 0 then
    Exit;

  LNodes := GetDisplayNodes;
  LNode := LNodes[LIndex];

  { 체크박스 자리 — 체크만 뒤집고 선택·펼침에는 손대지 않는다(체크와 선택은 독립).
    세로는 행 전체를 받는다 — 글리프 높이로 좁히면 행 위아래 몇 px 에서 클릭이 빗나간다. }
  if FShowCheckBoxes and (AButton = mbLeft) then
  begin
    var LChkBand := CheckBoxRect(LNode, AY, 0);
    if (AX >= LChkBand.Left) and (AX < LChkBand.Right) then
    begin
      ToggleNodeCheck(LNode);
      Exit;
    end;
  end;

  { 토글 글리프 자리 — 펼침만 뒤집고 <b>선택에는 손대지 않는다</b>(체크박스와 같은 몸가짐).
    주의: <c>ToggleOnNodeClick</c> 이 켜져 있으면 아래 본문 경로가 어차피 토글하므로 지나간다. }
  if not FToggleOnNodeClick and (AButton = mbLeft) then
  begin
    var LGlyphL := 0;
    var LGlyphR := 0;

    if ExpandGlyphBand(LNode, LGlyphL, LGlyphR) and (AX >= LGlyphL) and (AX < LGlyphR) then
    begin
      ToggleNodeExpand(LNode, LIndex);

      { 주의: <b>나가기 전에 다시 그린다</b>. <c>AnimateCollapse</c> 가 꺼져 있으면 <c>ToggleNodeExpand</c> 는 상태와
        표시 목록만 바꾸고 <b>그리기를 예약하지 않는다</b> — 본문 경로는 이 메서드 끝의
        <c>InvalidateTree</c> 가 그것을 맡았는데, 여기서 먼저 <c>Exit</c> 하면 화면은 <b>다음
        마우스 이동이 올 때까지</b> 옛 모양 그대로다. 애니 중이면 애니가 스스로 예약한다. }
      if FAnimNode = nil then
      begin
        InvalidateTree;
      end;

      Exit;
    end;
  end;

  { 아이콘 자리(IconTogglesExpand) — 토글 글리프 자리와 같은 몸가짐: 펼침만 뒤집는다. 아이콘은 글자가
    시작하는 자리(PaintNode 의 LX)에 아이콘 크기만큼 그려진다. }
  if FIconTogglesExpand and not FToggleOnNodeClick and (AButton = mbLeft) and IsExpandable(LNode) and
    (Assigned(NodeIconBitmap(LNode)) or (ItemIcon(FImagesLink.Images, LNode.ImageIndex, LNode.IconName) <> nil)) then
  begin
    var LIconL := TextLeftPx + LNode.Depth * FNodeIndent - ScrollLeft + CheckBoxSpace;
    if (AX >= LIconL) and (AX < LIconL + MulDiv(TV_ICON_SIZE, CurrentPPI, 96)) then
    begin
      ToggleNodeExpand(LNode, LIndex);
      if FAnimNode = nil then
        InvalidateTree;
      Exit;
    end;
  end;

  { 선택 갱신 — 다중 선택이면 Ctrl/Shift 를 해석하고, 아니면 단일 선택이다. }
  FPressedOffNode := False;
  UpdateSelectionFromInput(LIndex, AShift);

  if AButton = mbLeft then
  begin
    { 드래그 준비. 주의: 못 하는 일에는 자리를 내주지 않는다 — 무조건 FDragNode 를 세우면
      AllowDragReorder 가 꺼져 있어도 삽입선까지 그려 놓고 놓으면 아무 일도 없다. }
    if CanDragReorder then
    begin
      FDragNode := LNode;
      FDragStartY := AY;
      FIsDragging := False;
    end
    else if Assigned(FOnNodeDragOut) then
    begin
      FOutNode := LNode;
      FOutStart := Point(AX, AY);
    end;

    DoNodeClick(LNode);

    { OnNodeClick 콜백이 트리를 재구축/해제했으면 LNode 가 dangling 일 수 있다 — 현재 표시 목록에
      아직 존재할 때만 확장/축소를 진행한다(freed 노드 역참조 방지). 콜백이 형제 노드를
      추가/삭제해 LNode 의 행 인덱스가 바뀔 수 있으므로, 콜백 이전 LIndex 를 그대로 쓰지 않고
      IndexOf 재조회 결과로 갱신한다(stale LIndex → ComputeAnimBlock 의 잘못된 블록 reveal/범위
      예외 방지). }
    LIndex := GetDisplayNodes.IndexOf(LNode);
    if LIndex < 0 then
    begin
      FDragNode := nil;   // 콜백이 노드를 제거함 — dangling 드래그 방지
      Exit;
    end;

    { 확장/축소 토글 — reveal 높이 애니메이션 경로(ToggleNodeExpand). 접힘은 애니 완료(OnDone)
      시점에 BuildFlatList/InvalidateTree 로 확정되므로 여기서는 그 결과를 기다리지 않는다.
      주의: 다중 선택에서 Ctrl/Shift 를 누른 클릭은 "선택 범위를 넓히는" 조작이지 "펼치는" 조작이
      아니다 — 그때 펼치면 행이 밀려 방금 고른 범위가 눈앞에서 흐트러진다. }
    var LModifiedClick := FMultiSelect and ((ssCtrl in AShift) or (ssShift in AShift));
    if FToggleOnNodeClick and IsExpandable(LNode) and not LModifiedClick then
    begin
      ToggleNodeExpand(LNode, LIndex);
    end;
  end;

  // 선택이 실제로 바뀐 경우에만 선택 변경 이벤트를 발생시킨다(우클릭·댕글링 경로는 위에서 Exit).
  if FSelectedIndex <> LPrevSel then
  begin
    DoNodeSelect(GetSelectedNode);
  end;

  // reveal 애니 진행 중엔 InvalidateTree(UpdateContentHeight 포함)를 건너뛴다 — 애니가 트윈 중인
  // 콘텐츠 크기를 여기서 즉시 최종 크기로 되돌려버리는 것을 방지한다. ToggleNodeExpand/
  // StartCollapseAnim 이 이미 자체적으로 다시 그리도록 예약했다.
  if FAnimNode = nil then
  begin
    InvalidateTree;
  end;
end;

procedure TCustomTreeView.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LIndex: Integer;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if IsScrollDragging then
    Exit;

  { dragged out: past the system's distance, the press is the drag's (the handler's loop takes the mouse) }
  if (FOutNode <> nil) and (ssLeft in AShift) and ((Abs(AX - FOutStart.X) > GetSystemMetrics(SM_CXDRAG)) or
    (Abs(AY - FOutStart.Y) > GetSystemMetrics(SM_CYDRAG))) then
  begin
    var OutNode := FOutNode;
    FOutNode := nil;
    ReleaseCapture;
    if GetDisplayNodes.IndexOf(OutNode) >= 0 then
      FOnNodeDragOut(OutNode);
    Exit;
  end;
  if not (ssLeft in AShift) then
    FOutNode := nil;

  { 드래그 감지 }
  if (FDragNode <> nil) and not FIsDragging then
  begin
    if Abs(AY - FDragStartY) > 3 then
    begin
      FIsDragging := True;

      { 주의: <b>커서를 바꾼다</b> — <c>MouseUp</c> 이 <c>crDefault</c> 로 되돌리므로
        세우는 자리는 여기다. 삽입선은 <b>어디에 놓이는가</b>를 말할 뿐
        <b>지금 끌고 있다</b>를 말하지 않는다.
        주의: <c>MouseUp</c> 을 못 받는 길(캡처 상실·Alt+Tab)에서도 <b>전역 커서가 남으면 안 되므로</b>
          같은 자리에서 함께 되돌린다(<c>CancelNodeDrag</c>). }
      Screen.Cursor := crDrag;
    end;
  end;

  if FIsDragging then
  begin
    LIndex := GetNodeAt(AY);
    if LIndex <> FDropTargetIndex then
    begin
      FDropTargetIndex := LIndex;
      InvalidateTree;
    end;
    Exit;
  end;

  LIndex := GetNodeAt(AY);
  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    ChangeHotPart(LIndex);   { 노드 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    if HandleAllocated then
    begin
      var LR := Rect(0, EffectiveHeaderHeight, Width, Height);
      Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
    end;
  end;
end;

procedure TCustomTreeView.CancelNodeDrag;
begin
  if FIsDragging then
  begin
    Screen.Cursor := crDefault;
  end;

  FDragNode := nil;
  FIsDragging := False;
  FDropTargetIndex := -1;
end;

procedure TCustomTreeView.DoExit;
begin
  { 포커스를 잃었으면 끌던 것도 끝난 것이다 — 놓는 신호는 오지 않는다. }
  CancelNodeDrag;

  inherited;
end;

procedure TCustomTreeView.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if FIsDragging and (FDragNode <> nil) then
    DoNodeDrop(FDragNode, FDropTargetIndex);

  FDragNode := nil;
  FOutNode := nil;
  FIsDragging := False;
  FDropTargetIndex := -1;
  Screen.Cursor := crDefault;
end;

procedure TCustomTreeView.DblClick;
var
  LNode: TTreeNode;
  LNodes: TList<TTreeNode>;
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  if FPressedOffNode then
  begin
    { 토글을 빠르게 두 번 누른 것 — 두 번째도 한 번의 누름이다(그때는 MouseDown 이 오지 않는다). }
    var LPos := DblClickPos;
    var LAt := if LPos.Y < EffectiveHeaderHeight then -1 else GetNodeAt(LPos.Y);
    if (LAt >= 0) and (FAnimNode = nil) and not FToggleOnNodeClick then
    begin
      var LLeft := 0;
      var LRight := 0;
      LNode := GetDisplayNodes[LAt];
      if ExpandGlyphBand(LNode, LLeft, LRight) and (LPos.X >= LLeft) and (LPos.X < LRight) then
      begin
        ToggleNodeExpand(LNode, LAt);
        if FAnimNode = nil then
        begin
          InvalidateTree;
        end;
      end;
    end;

    Exit;
  end;

  LNodes := GetDisplayNodes;
  if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
  begin
    LNode := LNodes[FSelectedIndex];
    DoNodeDblClick(LNode);
  end;
end;

{ ---- Keyboard ---- }

function TCustomTreeView.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

procedure TCustomTreeView.KeyDown(var AKey: Word; AShift: TShiftState);
var
  LNodes: TList<TTreeNode>;
  LNode: TTreeNode;
  LPageSize: Integer;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  // reveal 애니 진행 중 방향키 등 탐색이 들어오면 콘텐츠 높이가 최종 크기로 즉시 확정됐다가 다음
  // OnStep 틱에 트윈값으로 되돌아가며 흔들린다(flash) — 탐색 처리 전에 애니를 정착시킨다
  // (MouseDown 은 FAnimNode<>nil 이면 히트 자체를 무시하므로 별도 확정이 불필요).
  FinalizeCollapseAnim;

  LNodes := GetDisplayNodes;

  var LPrevSel := FSelectedIndex;   // 키보드 탐색으로 선택이 바뀌면 OnNodeSelected 발화

  case AKey of
    VK_UP:
    begin
      if FSelectedIndex > 0 then
        Dec(FSelectedIndex)
      else
        FSelectedIndex := 0;
      EnsureVisible(FSelectedIndex);
      InvalidateTree;
      AKey := 0;
    end;

    VK_DOWN:
    begin
      if FSelectedIndex < LNodes.Count - 1 then
        Inc(FSelectedIndex)
      else
        FSelectedIndex := LNodes.Count - 1;
      EnsureVisible(FSelectedIndex);
      InvalidateTree;
      AKey := 0;
    end;

    VK_LEFT:
    begin
      if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
      begin
        LNode := LNodes[FSelectedIndex];
        if LNode.Expanded and IsExpandable(LNode) then
        begin
          LNode.Expanded := False;
          DoNodeCollapse(LNode);
          BuildFlatList;
          LNodes := GetDisplayNodes;
          if FSelectedIndex >= LNodes.Count then
            FSelectedIndex := LNodes.Count - 1;
        end
        else
        if LNode.Depth > 0 then
        begin
          { 부모 노드로 이동 }
          for var I := FSelectedIndex - 1 downto 0 do
          begin
            if LNodes[I].Depth < LNode.Depth then
            begin
              FSelectedIndex := I;
              Break;
            end;
          end;
        end;

        EnsureVisible(FSelectedIndex);
        InvalidateTree;
      end;
      AKey := 0;
    end;

    VK_RIGHT:
    begin
      if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
      begin
        LNode := LNodes[FSelectedIndex];
        if IsExpandable(LNode) and not LNode.Expanded then
        begin
          LNode.Expanded := True;
          DoNodeExpand(LNode);
          BuildFlatList;
        end
        else
        if IsExpandable(LNode) and (FSelectedIndex < LNodes.Count - 1) then
        begin
          { 이미 펼쳐져 있으면 첫 자식으로 — Windows 트리와 같다(표시 목록에서 바로 다음 줄이 첫 자식). }
          Inc(FSelectedIndex);
          EnsureVisible(FSelectedIndex);
        end;
        InvalidateTree;
      end;
      AKey := 0;
    end;

    { 숫자패드: + 펼치기, - 접기, * 이 노드와 모든 하위 노드 펼치기 }
    VK_ADD, VK_SUBTRACT, VK_MULTIPLY:
    begin
      if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
      begin
        LNode := LNodes[FSelectedIndex];
        if IsExpandable(LNode) then
        begin
          if AKey = VK_SUBTRACT then
          begin
            if LNode.Expanded then
            begin
              LNode.Expanded := False;
              DoNodeCollapse(LNode);
            end;
          end
          else
          begin
            if not LNode.Expanded then
            begin
              LNode.Expanded := True;
              DoNodeExpand(LNode);
            end;

            if AKey = VK_MULTIPLY then
            begin
              Inc(FFlatRebuildLock);
              try
                var LPending := TList<TTreeNode>.Create;
                try
                  LPending.Add(LNode);
                  while LPending.Count > 0 do
                  begin
                    var LCurrent := LPending.Last;
                    LPending.Delete(LPending.Count - 1);
                    for var I := 0 to LCurrent.Children.Count - 1 do
                    begin
                      var LChild := LCurrent.Children[I];
                      if IsExpandable(LChild) then
                      begin
                        LChild.Expanded := True;
                        LPending.Add(LChild);
                      end;
                    end;
                  end;
                finally
                  LPending.Free;
                end;
              finally
                Dec(FFlatRebuildLock);
              end;
            end;
          end;

          BuildFlatList;
          LNodes := GetDisplayNodes;
          if FSelectedIndex >= LNodes.Count then
          begin
            FSelectedIndex := LNodes.Count - 1;
          end;
          EnsureVisible(FSelectedIndex);
        end;
        InvalidateTree;
      end;
      AKey := 0;
    end;

    VK_RETURN:
    begin
      if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
        DoNodeDblClick(LNodes[FSelectedIndex]);
      AKey := 0;
    end;

    VK_HOME:
    begin
      if LNodes.Count > 0 then
      begin
        FSelectedIndex := 0;
        ScrollTop := 0;
        InvalidateTree;
      end;
      AKey := 0;
    end;

    VK_END:
    begin
      if LNodes.Count > 0 then
      begin
        FSelectedIndex := LNodes.Count - 1;
        EnsureVisible(FSelectedIndex);
        InvalidateTree;
      end;
      AKey := 0;
    end;

    VK_PRIOR:
    begin
      { 표시 노드 높이를 누적해 뷰포트에 맞는 페이지 크기 계산 (nil 전달 제거, 가변 높이 대응) }
      var LViewH := Height - EffectiveHeaderHeight - EffectiveStatusHeight;
      var LAccH := 0;
      LPageSize := 0;
      for var K := 0 to LNodes.Count - 1 do
      begin
        var LNH := GetNodeHeight(LNodes[K]);
        if LAccH + LNH > LViewH then
          Break;
        Inc(LAccH, LNH);
        Inc(LPageSize);
      end;
      LPageSize := System.Math.Max(1, LPageSize);
      FSelectedIndex := System.Math.Max(0, FSelectedIndex - LPageSize);
      EnsureVisible(FSelectedIndex);
      InvalidateTree;
      AKey := 0;
    end;

    VK_NEXT:
    begin
      { 표시 노드 높이를 누적해 뷰포트에 맞는 페이지 크기 계산 (nil 전달 제거, 가변 높이 대응) }
      var LViewH := Height - EffectiveHeaderHeight - EffectiveStatusHeight;
      var LAccH := 0;
      LPageSize := 0;
      for var K := 0 to LNodes.Count - 1 do
      begin
        var LNH := GetNodeHeight(LNodes[K]);
        if LAccH + LNH > LViewH then
          Break;
        Inc(LAccH, LNH);
        Inc(LPageSize);
      end;
      LPageSize := System.Math.Max(1, LPageSize);
      FSelectedIndex := System.Math.Min(LNodes.Count - 1, FSelectedIndex + LPageSize);
      EnsureVisible(FSelectedIndex);
      InvalidateTree;
      AKey := 0;
    end;

    VK_BACK:
    begin
      if FFilterText <> '' then
      begin
        Delete(FFilterText, Length(FFilterText), 1);
        DoFilterChanged;
      end;
      AKey := 0;
    end;

    VK_F10:  { Shift+F10 → 컨텍스트 메뉴 }
    begin
      if ssShift in AShift then
      begin
        if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
        begin
          { 표시 노드 높이를 누적해 정확한 Y 계산 (nil 전달 제거, 가변 높이 대응) }
          var LMenuY := EffectiveHeaderHeight - ScrollTop;
          for var K := 0 to FSelectedIndex - 1 do
            Inc(LMenuY, GetNodeHeight(LNodes[K]));
          var LCurNodeH := GetNodeHeight(LNodes[FSelectedIndex]);
          var LPt := ClientToScreen(Point(Width div 3, LMenuY + LCurNodeH div 2));
          DoNodeContextMenu(LNodes[FSelectedIndex], LPt.X, LPt.Y);
        end;
        AKey := 0;
      end;
    end;

    VK_APPS:  { 컨텍스트 메뉴 키 (Menu 키) }
    begin
      if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
      begin
        { 표시 노드 높이를 누적해 정확한 Y 계산 (nil 전달 제거, 가변 높이 대응) }
        var LMenuY := EffectiveHeaderHeight - ScrollTop;
        for var K := 0 to FSelectedIndex - 1 do
          Inc(LMenuY, GetNodeHeight(LNodes[K]));
        var LCurNodeH := GetNodeHeight(LNodes[FSelectedIndex]);
        var LPt := ClientToScreen(Point(Width div 3, LMenuY + LCurNodeH div 2));
        DoNodeContextMenu(LNodes[FSelectedIndex], LPt.X, LPt.Y);
      end;
      AKey := 0;
    end;

    VK_DELETE:
    begin
      if (FSelectedIndex >= 0) and (FSelectedIndex < LNodes.Count) then
        DoNodeDelete(LNodes[FSelectedIndex]);
      AKey := 0;
    end;

    VK_ESCAPE:
    begin
      if FFilterText <> '' then
        ClearFilter;
      AKey := 0;
    end;

    VK_F2:
    begin
      if FAllowNodeEdit then
      begin
        BeginNodeEdit(GetSelectedNode);
        AKey := 0;
      end;
    end;

    VK_SPACE:
    begin
      { 체크박스가 켜져 있을 때만 가로챈다 — 꺼져 있으면 WM_CHAR 로 흘러가
        인라인 필터에 공백으로 들어간다. AKey:=0 이 그 WM_CHAR 생성을 막는다. }
      if FShowCheckBoxes then
      begin
        var LSpaceNode := GetSelectedNode;
        if Assigned(LSpaceNode) then
        begin
          ToggleNodeCheck(LSpaceNode);
        end;

        AKey := 0;
      end;
    end;

    Ord('A'):
    begin
      if (ssCtrl in AShift) and FMultiSelect then
      begin
        SelectAll;
        AKey := 0;
      end;
    end;
  end;

  // 키보드 탐색으로 선택이 실제로 바뀐 경우에만 선택 변경 이벤트를 발생시킨다.
  if FSelectedIndex <> LPrevSel then
  begin
    { 다중 선택에서는 방향키 이동도 선택 집합을 다시 잡는다 — Shift 면 앵커부터 범위로 넓히고,
      아니면 그 행 하나로 접는다(UpdateSelectionFromInput 이 두 경우를 모두 처리). }
    if FMultiSelect then
    begin
      UpdateSelectionFromInput(FSelectedIndex, AShift);
    end;

    DoNodeSelect(GetSelectedNode);
  end;
end;

{ ---- WM Handlers ---- }

procedure TCustomTreeView.WMChar(var AMessage: TWMChar);
var
  LCh: Char;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  LCh := Char(AMessage.CharCode);
  if (LCh >= ' ') and (LCh <> #127) then
  begin
    FFilterText := FFilterText + LCh;
    DoFilterChanged;
  end;
end;

procedure TCustomTreeView.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;
  AMessage.Result := AMessage.Result or DLGC_WANTCHARS;
end;

{ ---- Paint ---- }

procedure TCustomTreeView.ThemeChanged;
begin
  Invalidate;
end;

procedure TCustomTreeView.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // DPI 변경 시 진행 중이던 reveal 애니가 저장해둔 블록 좌표(device px)가 새 배율과 어긋나므로
  // 안전하게 정지한다(BuildFlatList 의 인터럽트 가드와 동일한 이유).
  StopAnimIfActive;

  { 물리 픽셀로 보관하는 레이아웃 필드를 새 배율에 맞게 재계산 }
  FHeaderHeight := MulDiv(FHeaderHeight, M, D);
  FStatusHeight := MulDiv(FStatusHeight, M, D);
  FNodeIndent   := MulDiv(FNodeIndent, M, D);
  inherited;
  { inherited 이후 CurrentPPI가 새 DPI로 갱신됨 — 아이콘 크기 재계산 }
  if Assigned(FExpandBtn) then
    FExpandBtn.IconSize := MulDiv(TV_ICON_SIZE, CurrentPPI, 96);

  { 주의: 스크롤 범위(내용 크기)는 옛 배율의 픽셀로 저장돼 있다 — 줄 높이·글자 폭이 바뀌었으니 다시 잰다.
    안 재면 모니터를 옮긴 뒤 끝까지 스크롤되지 않거나 빈 자리가 남는다. }
  if HandleAllocated then
  begin
    UpdateContentHeight;
  end;

  Invalidate;
end;

procedure TCustomTreeView.Resize;
begin
  inherited;
  RecalcHeaderLayout;
end;

procedure TCustomTreeView.PaintHeader(AD2D: TD2DCanvas; const ARect: TRect);
begin
  if ARect.Height <= 0 then
  begin
    Exit;
  end;

  { PaintHeader 는 Paint 당 1회만 호출되므로(핫패스 아님) 직접 해석한다. }
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
  var LHeaderBg: TColor;
  ResolveStyleColor(LHeaderStyle.Bg, Theme('tab.bar'), LHeaderBg);
  var LHeaderBorder: TColor;
  ResolveStyleColor(LHeaderStyle.BorderColor, Theme('border'), LHeaderBorder);

  AD2D.FillRect(ARect, LHeaderBg);
  AD2D.DrawHLine(ARect.Left, ARect.Right - 1, ARect.Bottom - 1, LHeaderBorder);
  { 검색박스/버튼이 자식 컨트롤로 렌더되므로 텍스트 플레이스홀더 불필요 }
end;

procedure TCustomTreeView.PaintNode(AD2D: TD2DCanvas; ANode: TTreeNode;
  AIndex, AY, AH: Integer; ASelected, AHover: Boolean);
var
  LX: Integer;
  LTextColor: TColor;
begin
  { 96DPI 기준 드로잉 상수를 현재 PPI 로 스케일 }
  var LIconSize      := MulDiv(TV_ICON_SIZE, CurrentPPI, 96);
  var LTextLeft      := TextLeftPx;
  var LToggleSize    := MulDiv(EffectiveExpandGlyphSize, CurrentPPI, 96);
  var LToggleGap     := MulDiv(EffectiveExpandGlyphGap, CurrentPPI, 96);
  var LIconTextGap   := MulDiv(TV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LSelLeftInset  := MulDiv(TV_SEL_BG_LEFT_INSET, CurrentPPI, 96);
  var LSelTopInset   := MulDiv(TV_SEL_BG_TOP_INSET, CurrentPPI, 96);
  var LSelRightInset := MulDiv(TV_SEL_BG_RIGHT_INSET, CurrentPPI, 96);
  var LSelBtmInset   := MulDiv(TV_SEL_BG_BTM_INSET, CurrentPPI, 96);

  LTextColor := NodeTextColor(ANode, ASelected, AHover);
  LX := LTextLeft + ANode.Depth * FNodeIndent - ScrollLeft;   // 가로 스크롤 오프셋 반영

  { 선택/호버 배경 — 색은 Paint 진입 시 1회 해석해 캐시한 필드(핫패스 회피).
    주의: 왼쪽 인셋이 토글 원을 침범하지 않게 자른다. 토글은 LX-Gap-Size ~ LX-Gap 을 차지하는데
    인셋(4)이 갭(2)보다 커서 자르지 않으면 선택 사각형이 원의 오른쪽을 파고든다. }
  var LSelLeft := LX - LSelLeftInset;
  if IsExpandable(ANode) then
  begin
    LSelLeft := System.Math.Max(LSelLeft, LX - LToggleGap);
  end;

  { hover 배경은 진행률만큼 차오르고 빠진다 — AHover(지금 hover 인가)로는 마우스가
    빠져나간 행을 그릴 수 없어 세기를 넘긴다. }
  { 주의: 불투명도 0.5 — TListBox 가 선택 배경에 쓰는 값과 같게 맞춘다(목록·트리가 한 화면에
    나란히 있을 때 농도가 달라 보이지 않게). selection 토큰이 이미 옅으므로 기본값(0.35)
    까지 내리면 흰 바탕에서 거의 사라지고, 1.0 은 검은 글자가 묻힐 만큼 진했다. }
  { 주의: 포커스가 없으면 선택 강조를 절반 아래로 죽인다(Windows 표준) — 그대로 진하면 키보드가
    지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다.
    주의: 이름 편집기가 포커스를 가져가면 트리 자신은 <c>Focused</c> 가 아니다 — 그것을 빼면
    <b>이름을 고치는 동안 그 줄의 강조가 흐려진다</b>. }
  var LHasFocus := Focused or (Assigned(FNodeEditor) and FNodeEditor.Visible);

  var LSelAlpha: Single := 0.5;
  if not LHasFocus then
  begin
    LSelAlpha := 0.22;
  end;

  { 주의: 오른쪽 끝은 뷰포트에서 — 스크롤바가 자리를 차지하면(<see cref="ScrollBarOverlay"/> False)
    이미 그만큼 좁혀져 있다. <c>Width</c> 를 쓰면 선택 배경이 바 밑으로 들어간다. }
  var LSelRect := Rect(LSelLeft, AY + LSelTopInset, ScrollViewportRect.Right - LSelRightInset,
    AY + AH - LSelBtmInset);
  AD2D.DrawSelectionBg(LSelRect, ASelected, PartHoverAlpha(AIndex), FPaintSelBg, FPaintHoverBg, MulDiv(3, CurrentPPI, 96), LSelAlpha);

  { 키보드 커서 — 화살표가 옮기는 행(FSelectedIndex)을 점선으로 두른다.
    주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다.
    주의: <b>여러 개를 고를 때만</b> 그린다.
      하나만 고르는 트리에서는 커서가 곧 선택이라 점선이 선택 배경을 한 번 더 두를 뿐이다.
      <c>TThumbView</c> 와 같은 규칙. }
  if LHasFocus and FMultiSelect and (AIndex = FSelectedIndex) then
  begin
    AD2D.DrawFocusRect(LSelRect, LTextColor, 0.55);
  end;

  { 계층 연결선(옵션) — 선택 배경 위, 토글·아이콘 아래 레이어에 그린다. }
  PaintNodeLines(AD2D, ANode, AIndex, AY, AH, LX, FPaintAccessoryFg);

  { 확장/축소 토글 — 글리프 SSOT(TGlyphs.DrawExpand)에 직접 위임한다. 다른 컨트롤이 쓰는
    DrawExpandToggle 래퍼(Vcl.Container.pas)는 Kind 를 egkDefault 로 고정하므로, 트리뷰만의
    기본 모양(ExpandGlyphKind, 기본 egkRoundRectSign)을 적용하려면 래퍼를 거치지 않고
    직접 호출해야 한다. 원/사각 모두 ARect 의 짧은 변에 맞춰 그리므로 배치식은 같다. }
  if IsExpandable(ANode) then
  begin
    var LToggleRect := Rect(
      LX - LToggleGap - LToggleSize,
      AY + (AH - LToggleSize) div 2,
      LX - LToggleGap,
      AY + (AH - LToggleSize) div 2 + LToggleSize
    );
    TGlyphs.DrawExpand(AD2D, LToggleRect, ANode.Expanded, AHover, CurrentPPI, FExpandGlyphKind, FPaintToggleFg);
  end;

  { 체크박스 — 확장 토글 오른쪽, 아이콘 왼쪽. 자리를 차지한 만큼 뒤(아이콘/텍스트)를 민다.
    글리프는 SSOT(TGlyphs.DrawCheckBox)에 위임하고, 부분 체크(cgsIndeterminate)는
    CheckState 가 자손을 집계해 정해 준다. }
  if FShowCheckBoxes then
  begin
    TGlyphs.DrawCheckBox(AD2D, CheckBoxRect(ANode, AY, AH), ANode.CheckState, AHover, Enabled, CurrentPPI);
    Inc(LX, CheckBoxSpace);
  end;

  { 아이콘 — 비트맵 우선, 없으면 Images/ImageIndex→IconName(SVG), 없고 leaf(자식없음)면 DefaultLeafIcon }
  var LBmp := NodeIconBitmap(ANode);
  if Assigned(LBmp) then
  begin
    AD2D.DrawBitmap(LBmp, Rect(LX, AY + (AH - LIconSize) div 2,
      LX + LIconSize, AY + (AH - LIconSize) div 2 + LIconSize));
    Inc(LX, LIconSize + LIconTextGap);
  end
  else
  begin
    var LIcon := ItemIcon(FImagesLink.Images, ANode.ImageIndex, ANode.IconName);
    if LIcon <> nil then
    begin
      LIcon.Draw(AD2D, LX, AY + (AH - LIconSize) div 2, LIconSize, LTextColor);
      Inc(LX, LIconSize + LIconTextGap);
    end
    else
    if (FDefaultLeafIcon <> '') and not GetNodeHasChildren(ANode) then
    begin
      SvgIcons.Draw(FDefaultLeafIcon, AD2D, LX, AY + (AH - LIconSize) div 2, LIconSize, FPaintAccessoryFg);
      Inc(LX, LIconSize + LIconTextGap);
    end;
  end;

  { 텍스트 — 가용 폭(노드 시작 ~ 컨트롤 우측)을 넘으면 말줄임표(...)로 잘라 다른 행/영역을
    침범하지 않게 한다. DrawTextRect 는 rect 내 세로 중앙 정렬 + ATrimming=True 로 말줄임.
    APadding=0: rect 를 이미 정확히 잡았으므로 추가 패딩은 잘림만 유발한다. }
  var LTextRight := ScrollViewportRect.Right - LSelRightInset;

  { 주의: 배지를 먼저 그리고 글자의 오른쪽 끝을 배지 앞으로 당긴다 — 글자가 먼저면 긴 이름이 배지 밑으로 들어간다.
    모양은 LumiMD 검색 결과 머리줄의 수 배지와 같다(같은 동그라미). }
  var LBadgeW := NodeBadgeWidth(AD2D, ANode);
  if LBadgeW > 0 then
  begin
    var LBadgeH := MulDiv(TV_BADGE_H, CurrentPPI, 96);
    var LBadgePad := MulDiv(TV_BADGE_PAD, CurrentPPI, 96);
    var LBadgeTop := AY + (AH - LBadgeH) div 2;
    var LBadge := Rect(LTextRight - LBadgeW, LBadgeTop, LTextRight, LBadgeTop + LBadgeH);

    PaintNodeBadge(AD2D, ANode, LBadge, LTextColor);
    LTextRight := LBadge.Left - LBadgePad;
  end;

  ANode.FTextTruncated := LTextRight <= LX;

  if LTextRight > LX then
  begin
    { 주의: Bold 노드만 잠시 굵은 폰트로 그리고 원래 폰트로 돌린다 — 캔버스 폰트는 페인트 시작 때
      한 번 세워 두고 전 노드가 공유하므로, 되돌리지 않으면 이후 노드까지 굵어진다. }
    if ANode.Bold then
    begin
      AD2D.SetFont(Font.Name, Font.Size, True);
    end;

    // 잘렸는지는 그리는 이 폰트로 잰다 — 굵은 노드를 보통 폰트로 재면 덜 잘린 것으로 읽힌다.
    if FShowTruncatedHints then
    begin
      ANode.FTextTruncated := AD2D.TextWidth(ANode.Text) > LTextRight - LX;
    end;

    var LTextDrawn := False;
    if Assigned(FOnDrawNodeText) then
      FOnDrawNodeText(ANode, AD2D, Rect(LX, AY, LTextRight, AY + AH), LTextDrawn);
    if not LTextDrawn then
      AD2D.DrawTextRect(Rect(LX, AY, LTextRight, AY + AH), ANode.Text, taLeftJustify,
        LTextColor, 1.0, 0, True);

    if ANode.Bold then
    begin
      AD2D.SetFont(Font.Name, Font.Size);
    end;
  end;
end;

procedure TCustomTreeView.PaintNodeLines(AD2D: TD2DCanvas; ANode: TTreeNode;
  AIndex, AY, AH, ALX: Integer; AColor: TColor);
const
  MAX_LINE_DEPTH = 63;   // UInt64 마스크 한 비트가 한 레벨 — 그보다 깊으면 선을 접는다
begin
  if not FShowTreeLines or not Assigned(ANode) then
  begin
    Exit;
  end;

  { 플래그는 Paint 진입 시 만들어진다. 목록이 그 사이 바뀌었으면(파생이 PaintNode 를 따로
    부르는 등) 조용히 건너뛴다 — 어긋난 인덱스로 엉뚱한 선을 그리는 것보다 낫다. }
  if (AIndex < 0) or (AIndex > High(FPaintLineMask)) then
  begin
    Exit;
  end;

  var LToggleSize := MulDiv(EffectiveExpandGlyphSize, CurrentPPI, 96);
  var LToggleGap := MulDiv(EffectiveExpandGlyphGap, CurrentPPI, 96);
  var LMid := AY + AH div 2;

  { 주의: 세로축은 토글의 중심과 같다 — 토글이 있는 노드와 없는 노드의 선이 한 줄로 이어져 보인다.
    배치식이 PaintNode 의 토글 사각형과 같은 값(ALX·Gap·Size)에서 나오므로 서로 어긋나지 않는다. }
  var LCenterX := ALX - LToggleGap - LToggleSize div 2;
  var LMask := FPaintLineMask[AIndex];

  { 조상 레벨 — 아직 형제가 남은 레벨만 세로선을 잇는다(다 끝난 가지 아래로는 선을 늘어뜨리지 않는다). }
  for var LLv := 0 to System.Math.Min(ANode.Depth - 1, MAX_LINE_DEPTH) do
  begin
    if (LMask and (UInt64(1) shl LLv)) = 0 then
    begin
      Continue;
    end;

    AD2D.DrawVLine(LCenterX - (ANode.Depth - LLv) * FNodeIndent, AY, AY + AH, AColor, TV_LINE_ALPHA);
  end;

  { 자기 자리 — 위에서 내려와 노드로 갈라진다. 마지막 자식이면 중간에서 끊어 └ 가 된다. }
  var LTop := AY;
  var LBottom := AY + AH;

  { 주의: 표시 목록의 첫 행은 위로 이어질 부모도 앞선 형제도 없다 — 행 상단부터 그으면 선이
    허공에서 시작한다. 중앙(노드 자리)부터 아래로만 긋는다.
    스크롤로 위가 잘린 경우는 AIndex 가 0 이 아니므로 선이 그대로 이어진다. }
  if AIndex = 0 then
  begin
    LTop := LMid;
  end;

  if not FPaintLineSiblingAfter[AIndex] then
  begin
    LBottom := LMid;
  end;

  if IsExpandable(ANode) then
  begin
    { 토글 글리프가 세로축 한가운데를 차지하므로 그 위·아래로 나눠 그린다 — 선이 [+] 를
      가로지르면 글리프가 지저분해진다. }
    var LTogTop := AY + (AH - LToggleSize) div 2;
    var LTogBottom := LTogTop + LToggleSize;

    if LTogTop > LTop then
    begin
      AD2D.DrawVLine(LCenterX, LTop, LTogTop, AColor, TV_LINE_ALPHA);
    end;

    if LBottom > LTogBottom then
    begin
      AD2D.DrawVLine(LCenterX, LTogBottom, LBottom, AColor, TV_LINE_ALPHA);
    end;
  end
  else
  begin
    AD2D.DrawVLine(LCenterX, LTop, LBottom, AColor, TV_LINE_ALPHA);
  end;

  { 가로선 — 토글이 있으면 그 오른쪽 가장자리에서, 없으면 세로축에서 아이콘/텍스트 앞까지. }
  var LHStart := LCenterX;

  if IsExpandable(ANode) then
  begin
    LHStart := ALX - LToggleGap;
  end;

  if ALX > LHStart then
  begin
    AD2D.DrawHLine(LHStart, ALX, LMid, AColor, TV_LINE_ALPHA);
  end;
end;

procedure TCustomTreeView.PaintStatusBar(AD2D: TD2DCanvas; const ARect: TRect);
begin
  if ARect.Height <= 0 then
  begin
    Exit;
  end;

  { PaintStatusBar 도 Paint 당 1회만 호출된다(핫패스 아님) — PaintHeader 와 같은 부분(header)을
    공유한다: 상태바가 헤더와 시각적으로 동일한 "테마 스트립" 스타일이라 오늘도 같은
    tab.bar/border 리터럴을 쓴다(값 재사용, 시각적 통일 아님). }
  var LStatusStyle := ResolvedPartStyle('header', ssNormal);
  var LStatusBg: TColor;
  ResolveStyleColor(LStatusStyle.Bg, Theme('tab.bar'), LStatusBg);
  var LStatusBorder: TColor;
  ResolveStyleColor(LStatusStyle.BorderColor, Theme('border'), LStatusBorder);

  AD2D.FillRect(ARect, LStatusBg);
  AD2D.DrawHLine(ARect.Left, ARect.Right, ARect.Top, LStatusBorder);
  if FStatusText <> '' then
  begin
    var LPad := MulDiv(TV_STATUS_PADDING, CurrentPPI, 96);
    PushPartStyleFont(AD2D, LStatusStyle, Font.Name, Font.Size);
    AD2D.DrawTextRect(Rect(ARect.Left + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom),
      FStatusText, taLeftJustify, FPaintAccessoryFg);
    PopPartStyleFont(AD2D, Font.Name, Font.Size);
  end;
end;

procedure TCustomTreeView.BuildTreeLineFlags(ANodes: TList<TTreeNode>);
const
  MAX_LINE_DEPTH = 63;
begin
  var LCount := 0;

  if Assigned(ANodes) then
  begin
    LCount := ANodes.Count;
  end;

  SetLength(FPaintLineSiblingAfter, LCount);
  SetLength(FPaintLineMask, LCount);

  if LCount = 0 then
  begin
    Exit;
  end;

  { 1) 뒤에서 앞으로 — 각 노드에 "같은 부모의 다음 형제"가 있는지. 자기보다 얕은 노드를 지나면
    그보다 깊은 레벨에서 봤던 형제는 다른 부모의 것이 되므로 함께 지운다(비트 마스킹 한 번으로). }
  var LSeen: UInt64 := 0;

  for var I := LCount - 1 downto 0 do
  begin
    var LBit := UInt64(1) shl System.Math.Min(ANodes[I].Depth, MAX_LINE_DEPTH);

    FPaintLineSiblingAfter[I] := (LSeen and LBit) <> 0;
    LSeen := (LSeen and (LBit - 1)) or LBit;
  end;

  { 2) 앞에서 뒤로 — 조상 레벨 마스크. 노드를 그릴 때는 자기보다 얕은 비트만 읽는다. }
  var LMask: UInt64 := 0;

  for var I := 0 to LCount - 1 do
  begin
    FPaintLineMask[I] := LMask;

    var LBit := UInt64(1) shl System.Math.Min(ANodes[I].Depth, MAX_LINE_DEPTH);

    if FPaintLineSiblingAfter[I] then
    begin
      LMask := LMask or LBit;
    end
    else
    begin
      LMask := LMask and not LBit;
    end;
  end;
end;

function TCustomTreeView.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

procedure TCustomTreeView.Paint;
var
  LNodes: TList<TTreeNode>;
  LY, I: Integer;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  LNodes := GetDisplayNodes;

  { 연결선 플래그는 노드 루프 앞에서 1회만 만든다 — 노드마다 계산하면 O(n²) 이 된다.
    켜져 있을 때만 값을 치른다. }
  if FShowTreeLines then
  begin
    BuildTreeLineFlags(LNodes);
  end;

  InitD2D;
  if (D2D <> nil) and D2D.BeginDraw(Canvas, ClientRect) then
  begin
    try
      { 주의: <b>배율까지 함께 세운다</b>(PrepareCanvasFont) — 여기는 BeginD2DPaint 를 거치지 않아,
        글꼴만 세우면 캔버스의 PPI 가 <b>캔버스를 만든 순간의 값</b>에 굳는다. 주 모니터가 125% 면
        100% 모니터에서도 글자를 125% 로 그린다. }
      PrepareCanvasFont;

      { 콘텐츠 배경 box — 스타일 background 지정 시 그 색, 미지정 시 Color, Color 도 미설정이면
        테마 배경(Vcl.ListView 의 D2D.Clear(Theme('bg')) 와 동일 폴백).
        주의: Color 가 clNone/clDefault 인 채로 FillRect 하면 배경이 전혀 칠해지지 않아, 이전
        프레임과 아래 컨트롤의 픽셀이 그대로 비치고 노드 텍스트가 겹쳐 보인다.
        ResolvedStyle 은 노드 루프 밖에서 1회만 호출(핫패스). }
      var LStyle := ResolvedStyle(ssNormal);
      var LBgCol: TColor;
      { 정한 Color 는 앱의 CSS 보다 먼저, 트리 자신의 Style 보다는 나중이다 }
      var LOwnColor := (PlainColor <> clNone) and (PlainColor <> clDefault) and (PlainColor <> clWindow) and (PlainColor <> clBtnFace);
      if not ChosenBackground(ssNormal, LBgCol) and
        ((LOwnColor and not LStyle.BgOverChosen) or not ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol)) then
      begin
        LBgCol := PlainColor;
        { [platform] clWindow and clBtnFace (the defaults, a parent's colour taken over) are the theme's background too - the
          light theme's is white as well, the dark one's is not: a tree left at clWindow stayed white }
        if (LBgCol = clNone) or (LBgCol = clDefault) or (LBgCol = clWindow) or (LBgCol = clBtnFace) then
        begin
          LBgCol := Theme('bg');
        end;
      end;

      D2D.FillRect(ClientRect, LBgCol);

      { 빈 트리 안내 — 판정은 여기서(무엇이 "비었나"는 파생만 안다), 그리기는 베이스에서. }
      if LNodes.Count = 0 then
      begin
        PaintEmptyText;
      end;

      { 노드 렌더 색 — PaintNode(가상, 핫패스)가 매 노드마다 다시 해석하지 않도록
        여기서 1회만 부분(part) 스타일을 읽어 필드에 캐시한다. }
      var LNodeStyle := ResolvedPartStyle('item', ssNormal);
      if not ChosenTextColor(ssNormal, FPaintNodeFg, 'item') then
      begin
        ResolveStyleColor(LNodeStyle.Fg, Theme('text'), FPaintNodeFg);
      end;

      var LAccessoryStyle := ResolvedPartStyle('accessory', ssNormal);
      ResolveStyleColor(LAccessoryStyle.Fg, Theme('text.secondary'), FPaintAccessoryFg);

      { 주의: <b>토글만 따로 진하게 할 수 있다</b>(<see cref="ExpandGlyphStrong"/>). 기본은 다른
        장식(트리 선·잎 아이콘·상태 글자)과 <b>같은 흐린 색</b>인데, 둘레 없는 꺾쇠
        (<c>egkChevron</c>)에서는 그 색이 너무 조용해 <b>접을 수 있다는 것이 눈에 안 띈다</b>
        본문 색을 쓰면 글자와 같은 무게가 된다. }
      FPaintToggleFg := FPaintAccessoryFg;

      if FExpandGlyphStrong then
      begin
        ResolveStyleColor(LNodeStyle.Fg, Theme('text'), FPaintToggleFg);
      end;

      { 주의: 선택 배경은 accent(브랜드 색)가 아니라 <c>selection</c> 토큰이다 — 탐색기·목록이
        쓰는 그 옅은 파랑(라이트 #ADD6FF)이고, 검은 글자가 그 위에서 읽힌다.
        accent 를 옅게 깔면 색이 진해 글자가 묻히고, 다른 뷰어(Vcl.HexViewer 등)와도 어긋났다. }
      var LSelStyle := ResolvedPartStyle('item', ssSelected);
      ResolveStyleColor(LSelStyle.Bg, Theme('selection'), FPaintSelBg);

      var LHoverStyle := ResolvedPartStyle('item', ssHover);
      ResolveStyleColor(LHoverStyle.Bg, Theme('border'), FPaintHoverBg);

      { 헤더 }
      var LEffHdr := EffectiveHeaderHeight;
      if FShowHeader then
        PaintHeader(D2D, Rect(0, 0, Width, FHeaderHeight));

      { 우측 테두리는 서브클래스에서 필요 시 PaintHeader/PaintStatusBar에서 처리 }

      if LNodes.Count > 0 then
      begin
        { 노드 렌더링 — 헤더 아래 클리핑 }
        D2D.PushClip(Rect(0, LEffHdr, Width, Height - EffectiveStatusHeight));

        // reveal 애니 진행 중이면(FAnimNode<>nil) 자식 블록 영역·아직 가려진 높이를 미리 계산해
        // 둔다 — 블록 내부 행은 [블록 상단, 블록 상단+드러난 높이] 로 클립하고, 블록 아래 행은
        // 가려진 높이만큼 위로 당겨 그린다(SetContentSize 트윈은 UpdateAnimContentSize 가 담당).
        var LAnimActive := FAnimNode <> nil;
        var LAnimBlockTop := 0;
        var LAnimBlockBottom := 0;
        var LAnimHiddenPx := 0;
        var LAnimClipBottom := 0;

        if LAnimActive then
        begin
          LAnimBlockTop := FAnimBlockTop;
          LAnimBlockBottom := FAnimBlockTop + FAnimBlockH;
          LAnimHiddenPx := FAnimBlockH - Round(FAnimProgress * FAnimBlockH);
          LAnimClipBottom := LAnimBlockTop - ScrollTop + LEffHdr + (FAnimBlockH - LAnimHiddenPx);
        end;

        LY := LEffHdr - ScrollTop;
        var LContentY := 0;   // 콘텐츠 좌표계 누적 Y(헤더/스크롤 제외) — 애니 블록 판정용
        for I := 0 to LNodes.Count - 1 do
        begin
          var LH := GetNodeHeight(LNodes[I]);
          var LRowY := LY;
          var LClipReveal := False;

          if LAnimActive then
          begin
            if (LContentY >= LAnimBlockTop) and (LContentY < LAnimBlockBottom) then
            begin
              // 블록 내부 행 — 아직 전혀 드러나지 않았으면 건너뛰고, 아니면 클립해 그린다.
              if LAnimClipBottom <= LRowY then
              begin
                Inc(LY, LH);
                Inc(LContentY, LH);
                Continue;
              end;

              LClipReveal := True;
            end
            else
            if LContentY >= LAnimBlockBottom then
            begin
              // 블록 아래 행 — 아직 덜 펼쳐진 만큼 위로 당겨 그린다.
              LRowY := LRowY - LAnimHiddenPx;
            end;
          end;

          if LRowY + LH > LEffHdr then
          begin
            if LRowY >= Height then
            begin
              Break;
            end;

            if LClipReveal then
            begin
              D2D.PushClip(Rect(0, LRowY, Width, System.Math.Min(LRowY + LH, LAnimClipBottom)));
            end;

            PaintNode(D2D, LNodes[I], I, LRowY, LH, IsIndexSelected(I), I = FHoverIndex);

            if LClipReveal then
            begin
              D2D.PopClip;
            end;
          end;

          Inc(LY, LH);
          Inc(LContentY, LH);
        end;

        D2D.PopClip;
      end;

      { 상태바 }
      var LStatusY := Height - EffectiveStatusHeight;
      PaintStatusBar(D2D, Rect(0, LStatusY, Width, Height));

      { 스크롤바 }
      D2D.PushClip(Rect(0, LEffHdr, Width, Height - EffectiveStatusHeight));
      PaintScrollBars(D2D);
      D2D.PopClip;

      { 주의: <b>테두리를 그린다</b>. 베이스가 <c>TBorderedControl</c> 이라
        <c>Border.Visible</c> 프로퍼티가 있으므로 여기서 <c>DrawBorder</c> 를 불러야 켠 값이 보인다 —
        안 부르면 오류도 경고도 없이 아무 일도 일어나지 않는다.
        주의: <b>맨 마지막</b>이다 — 내용·스크롤바 위에 얹혀야 경계가 끊기지 않는다. }
      DrawBorder(ssNormal);
    finally
      D2D.EndDraw;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TTreeView'}
procedure TTreeView.BuildFlatList;
begin
  inherited;
end;
{$ENDREGION}

{$REGION 'TCustomTreeView (IPrintable)'}

{ 노드의 깊이(뿌리=0). 부모를 타고 올라가 센다. }
function TreeNodeDepth(ANode: TTreeNode): Integer;
begin
  Result := 0;

  var LParent := ANode.Parent;
  while Assigned(LParent) do
  begin
    Inc(Result);
    LParent := LParent.Parent;
  end;
end;

function TCustomTreeView.PreparePrint(const APage: TPrintPageInfo): Integer;
const
  PRINT_ROW_H = 18;   { 인쇄 줄 높이(논리 단위) — 화면 DPI 와 무관하게 종이 기준 }
begin
  FPrintRowsPerPage := 0;

  if APage.ContentRect.Height <= 0 then
  begin
    Exit(0);
  end;

  FPrintRowsPerPage := Trunc(APage.ContentRect.Height / PRINT_ROW_H);
  if (FPrintRowsPerPage <= 0) or (FFlatNodes.Count = 0) then
  begin
    Exit(0);
  end;

  Result := (FFlatNodes.Count + FPrintRowsPerPage - 1) div FPrintRowsPerPage;
end;

procedure TCustomTreeView.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_ROW_H = 18;
  PRINT_FONT_PT = 9;
  PRINT_INDENT = 14;   { 한 단계 들여쓰기(논리 단위) }
begin
  if FPrintRowsPerPage <= 0 then
  begin
    Exit;
  end;

  ACanvas.SetFont(Font.Name, PRINT_FONT_PT);

  var LFirst := (APage.PageIndex - 1) * FPrintRowsPerPage;
  var LLast := LFirst + FPrintRowsPerPage - 1;
  if LLast >= FFlatNodes.Count then
  begin
    LLast := FFlatNodes.Count - 1;
  end;

  var LY := APage.ContentRect.Top;
  for var I := LFirst to LLast do
  begin
    var LNode := FFlatNodes[I];
    var LX := APage.ContentRect.Left + TreeNodeDepth(LNode) * PRINT_INDENT;

    { 체크박스를 켜 두었으면 상태를 글자로 남긴다 — 종이에서는 3상태를 색으로 구분할 수 없다. }
    var LText := LNode.Text;
    if FShowCheckBoxes then
    begin
      case LNode.CheckState of
        cgsChecked:       LText := '[v] ' + LText;
        cgsIndeterminate: LText := '[-] ' + LText;
      else
        LText := '[ ] ' + LText;
      end;
    end;

    ACanvas.DrawText(LText, LX, LY, TColorArgb.FromColor(clBlack));

    LY := LY + PRINT_ROW_H;
  end;
end;

{$ENDREGION}

{$REGION 'TCustomTreeView (IAccessibleControl)'}
function TCustomTreeView.UIARole: TUIARole;
begin
  Result := urTree;
end;

function TCustomTreeView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomTreeView.UIAValue: string;
begin
  // 트리 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCustomTreeView.UIAPatterns: TUIAPatterns;
begin
  // 트리 루트는 선택 컨테이너(Selection) — 개별 노드가 SelectionItem/ExpandCollapse/Invoke 를 갖는다.
  Result := [upSelection, upScroll];
end;

function TCustomTreeView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomTreeView.UIAInvoke;
begin
  // 트리 루트는 Invoke 대상 아님(no-op).
end;

function TCustomTreeView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomTreeView.UIAToggle;
begin
  // no-op.
end;

function TCustomTreeView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomTreeView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomTreeView.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LNodes: TList<TTreeNode>;
  LLastAtDepth: TDictionary<Integer, Integer>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 가시(펼쳐진 조상) 노드의 값복사 스냅샷을 반환한다.
  // Id = 가시 목록 인덱스(방문 순서) — 부모/자식 ParentId 참조가 같은 스냅샷 안에서 일관되게 유지된다.
  Result := nil;
  LNodes := GetDisplayNodes;
  if LNodes.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  LLastAtDepth := TDictionary<Integer, Integer>.Create;
  try
    var LY := EffectiveHeaderHeight - ScrollTop;
    for var I := 0 to LNodes.Count - 1 do
    begin
      var LNode := LNodes[I];
      var LH := GetNodeHeight(LNode);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTreeItem;
      LElement.Name := LNode.Text;
      // the node's way down from the root (Node_0_1: the second child of the first node): the same node keeps it
      // when another is opened above it and the display index (Id) moves on
      var LWay := '';
      var LWalker := LNode;
      while LWalker <> nil do
      begin
        LWay := '_' + IntToStr(LWalker.Index) + LWay;
        LWalker := LWalker.Parent;
      end;
      LElement.AutomationId := 'Node' + LWay;
      LElement.Value := LNode.SubText;
      LElement.Level := LNode.Depth;
      LElement.Expandable := IsExpandable(LNode);
      LElement.Expanded := LNode.Expanded;

      // 부모 Id: 깊이 D 노드의 부모는 직전에 방문한 깊이 D-1 노드(가시 목록은 DFS preorder 라 유효).
      if LNode.Depth <= 0 then
      begin
        LElement.ParentId := -1;
      end
      else
      begin
        var LParentIdx: Integer;
        if LLastAtDepth.TryGetValue(LNode.Depth - 1, LParentIdx) then
        begin
          LElement.ParentId := LParentIdx;
        end
        else
        begin
          LElement.ParentId := -1;
        end;
      end;

      // 이 노드를 자기 깊이의 '최근 노드'로 기록(후속 자식들의 부모 참조 대상).
      LLastAtDepth.AddOrSetValue(LNode.Depth, I);

      LElement.Selected := IsIndexSelected(I);
      { 체크박스가 켜져 있을 때만 토글 항목으로 보고한다 — 부분 체크는 UIA 에 별도 상태가
        없으므로(Checked 는 Boolean) "전부 체크"만 True 로 낸다. }
      LElement.Checked := FShowCheckBoxes and (LNode.CheckState = cgsChecked);

      // 노드 행 사각형(client) → 스크린 좌표.
      var LTopLeft := ClientToScreen(Point(0, LY));
      var LBotRight := ClientToScreen(Point(ClientWidth, LY + LH));
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      LElement.Patterns := [upSelectionItem, upExpandCollapse, upInvoke];
      if FShowCheckBoxes then
      begin
        LElement.Patterns := LElement.Patterns + [upToggle];
      end;

      LElement.Enabled := True;

      LList.Add(LElement);
      Inc(LY, LH);
    end;

    Result := LList.ToArray;
  finally
    LLastAtDepth.Free;
    LList.Free;
  end;
end;

procedure TCustomTreeView.UIAElementInvoke(const AId: Integer);
begin
  // 노드 활성화 — 선택으로 위임(그리드 관례와 동일).
  UIAElementSelect(AId);
end;

procedure TCustomTreeView.UIAElementSelect(const AId: Integer);
var
  LNodes: TList<TTreeNode>;
begin
  LNodes := GetDisplayNodes;
  if (AId < 0) or (AId >= LNodes.Count) then
  begin
    Exit;
  end;

  SelectedIndex := AId;
  EnsureVisible(AId);
  DoNodeClick(LNodes[AId]);
  InvalidateTree;
end;

procedure TCustomTreeView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
var
  LNodes: TList<TTreeNode>;
begin
  LNodes := GetDisplayNodes;
  if (AId < 0) or (AId >= LNodes.Count) then
  begin
    Exit;
  end;

  var LNode := LNodes[AId];
  if not IsExpandable(LNode) then
  begin
    Exit;
  end;

  if LNode.Expanded = AExpand then
  begin
    Exit;
  end;

  LNode.Expanded := AExpand;
  if AExpand then
  begin
    DoNodeExpand(LNode);
  end
  else
  begin
    DoNodeCollapse(LNode);
  end;

  BuildFlatList;
  InvalidateTree;
end;

function TCustomTreeView.UIASelected: Boolean;
begin
  // 트리 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TCustomTreeView.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomTreeView.UIAElementToggle(const AId: Integer);
begin
  // 체크박스를 켠 트리에서만 의미가 있다(꺼져 있으면 no-op).
  if not FShowCheckBoxes then
  begin
    Exit;
  end;

  var LNodes := GetDisplayNodes;
  if (AId < 0) or (AId >= LNodes.Count) then
  begin
    Exit;
  end;

  ToggleNodeCheck(LNodes[AId]);
end;

function TCustomTreeView.UIARange: TUIARange;
begin
  // 트리는 RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomTreeView.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomTreeView.UIAExpanded: Boolean;
begin
  // 루트 자체의 ExpandCollapse 패턴 미지원(개별 노드가 담당).
  Result := False;
end;

procedure TCustomTreeView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TCustomTreeView (복사·IEditTarget)'}
procedure TCustomTreeView.CopyToClipboard;
begin
  var LNodes := GetDisplayNodes;
  if LNodes.Count = 0 then
  begin
    Exit;
  end;

  var LSB := TStringBuilder.Create;
  try
    for var I := 0 to LNodes.Count - 1 do
    begin
      { 주의: 선택 판정은 IsIndexSelected 하나로 — 단일/다중 모드의 진실원본이 다르므로
        여기서 직접 읽으면 모드를 오갈 때 화면과 어긋난다(그 함수의 주석 참조). }
      if not IsIndexSelected(I) then
      begin
        Continue;
      end;

      if LSB.Length > 0 then
      begin
        LSB.AppendLine;
      end;

      { 깊이만큼 탭 — 붙여 넣은 곳에서도 계층이 보인다. }
      for var D := 0 to LNodes[I].Depth - 1 do
      begin
        LSB.Append(#9);
      end;

      LSB.Append(LNodes[I].Text);
    end;

    if LSB.Length > 0 then
    begin
      Clipboard.AsText := LSB.ToString;
    end;
  finally
    LSB.Free;
  end;
end;

function TCustomTreeView.CanCut: Boolean;
begin
  Result := False;
end;

function TCustomTreeView.CanCopy: Boolean;
begin
  { 고른 것이 하나라도 있어야 한다 — 전체 복사는 하지 않는다. }
  var LNodes := GetDisplayNodes;
  for var I := 0 to LNodes.Count - 1 do
  begin
    if IsIndexSelected(I) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomTreeView.CanPaste: Boolean;
begin
  Result := False;
end;

function TCustomTreeView.CanDelete: Boolean;
begin
  Result := False;
end;

function TCustomTreeView.CanSelectAll: Boolean;
begin
  { 전체 선택은 다중 선택 모드에서만 뜻이 있다. }
  Result := FMultiSelect and (GetDisplayNodes.Count > 0);
end;

procedure TCustomTreeView.EditCut;
begin
  { 읽기 전용. }
end;

procedure TCustomTreeView.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomTreeView.EditPaste;
begin
  { 읽기 전용. }
end;

procedure TCustomTreeView.EditDelete;
begin
  { 읽기 전용. }
end;

procedure TCustomTreeView.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

{$REGION 'TCustomTreeView (IViewTarget)'}
function TCustomTreeView.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwExpandAll, vwCollapseAll];
end;

procedure TCustomTreeView.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwExpandAll:
      ExpandAll;
    vwCollapseAll:
      CollapseAll;
  end;
end;
{$ENDREGION}

var
  TreeViewResStrings: array[0..4] of TResStringItem;

initialization
  TreeViewResStrings[0].Res := @STreeViewJsonNodeEmpty; TreeViewResStrings[0].Name := 'STreeViewJsonNodeEmpty';
  TreeViewResStrings[1].Res := @STreeViewJsonParseFailed; TreeViewResStrings[1].Name := 'STreeViewJsonParseFailed';
  TreeViewResStrings[2].Res := @STreeViewJsonParseFailedGeneric; TreeViewResStrings[2].Name := 'STreeViewJsonParseFailedGeneric';
  TreeViewResStrings[3].Res := @STreeViewJsonRootNotArray; TreeViewResStrings[3].Name := 'STreeViewJsonRootNotArray';
  TreeViewResStrings[4].Res := @STreeViewJsonFileNotFound; TreeViewResStrings[4].Name := 'STreeViewJsonFileNotFound';
  RegisterLangStrings('Vcl.TreeView', TreeViewResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TTreeView]);

finalization
  UnregisterLangStrings(TreeViewResStrings);

end.
