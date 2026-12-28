/// <summary>
///   칸반(워크플로) 보드 — 열(단계)과 카드로 일감을 옮겨 가며 관리하는 컨트롤.
///   가로 그룹(스윔레인)을 함께 쓸 수 있다.
/// </summary>
/// <remarks>
///   <para>주의: <b>규칙은 컨트롤이 정하지 않는다.</b> "검토에서 완료로 바로 갈 수 없다" 같은 상태
///   전이 규칙·권한·서버 동기화는 앱의 몫이다. 컨트롤은 보여 주고 옮기고 알리는 데까지 하며,
///   이동을 막을 자리는 <see cref="TKanban.OnCardMoving"/> 의 <c>AAllow</c> 하나다.</para>
///
///   <para>주의: <b>카드는 열이 소유하고 레인은 카드의 <u>속성</u>이다.</b> 열×레인 2차원으로 소유를
///   나누면 레인을 지울 때 카드가 갈 곳을 잃는다. 이 구조에서는 레인을 지워도 카드는 열에 남고,
///   가리키던 레인이 없으면 <b>첫 레인</b>에 모인다.</para>
///
///   <para>주의: <b>레인을 하나도 두지 않으면 평범한 보드</b>가 된다(레인 머리글도 그리지 않는다).
///   스윔레인은 켜고 끄는 스위치가 아니라 <c>Lanes</c> 가 비었는지로 갈린다 — 스위치를 따로
///   두면 "켰는데 레인이 없어 빈 화면" 같은 상태가 생긴다.</para>
/// </remarks>
unit Vcl.Kanban;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,  { MulDiv — 96DPI 논리값을 현재 DPI 로 }
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.AnimTypes,     { TEaseKind — 집기·안착·되돌아가기의 이징 }
  Vcl.Canvas,        { TCanvasBase — IPrintable.PrintPage 의 캔버스 }
  Vcl.Direct2D,
  Vcl.Edit,          { TEdit — 카드 제목 인라인 편집기 }
  Vcl.PropertyTypes,      { TProperty — 카드 모양 묶음(하위 객체) }
  Vcl.RichText,      { IRichTextRenderer — 카드 본문을 HTML 로 그린다(구현은 FBHtml 이 등록) }
  Vcl.Printers,         { IPrintable — 인쇄 계약 }
  Vcl.ScrollControl,
  Vcl.Controls,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl — 열·레인·카드 3계층을 UIA 트리로 }
{$ENDREGION}

type
  TKanban = class;
  TKanbanColumn = class;

  /// <summary>
  ///   카드의 <b>모양</b>(테두리·모서리·그림자·여백)을 한 묶음으로 노출한다.
  /// </summary>
  /// <remarks>
  ///   <para>주의: 색 하나만 바꾸려고 <see cref="TKanban.OnDrawCard"/> 로 카드를 통째로 다시
  ///   그리게 두지 않으려고 둔다 — OwnerDraw 로 가면 선택 표시·드래그 시 흐리기·그림자까지
  ///   앱이 다시 구현하게 되고, 앱마다 조금씩 다르게 틀린다.</para>
  ///   <para>여기서 안 되는 모양(그라디언트 카드·아바타·진행 막대)만 OwnerDraw 로 간다.</para>
  ///   <para>주의: <b>값은 96DPI 논리값</b>이다 — 그릴 때 현재 배율로 스케일한다.</para>
  /// </remarks>
  TKanbanCardStyle = class(TProperty)
  private
    FBorderColor: TColor;
    FBorderWidth: Single;
    FPadding: Integer;
    FRadius: Integer;
    FSelectedBorderColor: TColor;
    FSelectedBorderWidth: Single;
    FShadow: Boolean;
    FShadowAlpha: Single;
    FShadowColor: TColor;
    FShadowOffsetX: Integer;
    FShadowOffsetY: Integer;
    procedure SetBorderColor(AValue: TColor);
    procedure SetBorderWidth(AValue: Single);
    procedure SetPadding(AValue: Integer);
    procedure SetRadius(AValue: Integer);
    procedure SetSelectedBorderColor(AValue: TColor);
    procedure SetSelectedBorderWidth(AValue: Single);
    procedure SetShadow(AValue: Boolean);
    procedure SetShadowAlpha(AValue: Single);
    procedure SetShadowColor(AValue: TColor);
    procedure SetShadowOffsetX(AValue: Integer);
    procedure SetShadowOffsetY(AValue: Integer);
    function  IsBorderWidthStored: Boolean;
    function  IsSelectedBorderWidthStored: Boolean;
    function  IsShadowAlphaStored: Boolean;
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>테두리 색. <c>clNone</c>(기본)이면 테마의 옅은 테두리색.</summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>테두리 두께(px). 기본 1.</summary>
    property BorderWidth: Single read FBorderWidth write SetBorderWidth stored IsBorderWidthStored;
    /// <summary>카드 안쪽 여백(96DPI 논리값). 기본 6.</summary>
    property Padding: Integer read FPadding write SetPadding default 6;
    /// <summary>모서리 반지름(96DPI 논리값). 기본 4. 0 이면 각진 카드.</summary>
    property Radius: Integer read FRadius write SetRadius default 4;
    /// <summary>고른 카드의 테두리 색. <c>clNone</c>(기본)이면 테마의 강조색.</summary>
    property SelectedBorderColor: TColor read FSelectedBorderColor write SetSelectedBorderColor default clNone;
    /// <summary>고른 카드의 테두리 두께(px). 기본 1.</summary>
    /// <remarks>주의: 굵기로 선택을 나타내면 색맹 여부와 무관하게 읽힌다 — 색만으로 구분하지 않는 편이 낫다.</remarks>
    property SelectedBorderWidth: Single read FSelectedBorderWidth write SetSelectedBorderWidth stored IsSelectedBorderWidthStored;
    /// <summary>떠 있는·날아가는 카드에 그림자를 깔지. 기본 True.</summary>
    /// <remarks>제자리 카드에는 그리지 않는다 — 모든 카드에 그림자를 깔면 무엇이 들려 있는지 알 수 없다.</remarks>
    property Shadow: Boolean read FShadow write SetShadow default True;
    /// <summary>그림자 진하기(0~1). 기본 0.16.</summary>
    property ShadowAlpha: Single read FShadowAlpha write SetShadowAlpha stored IsShadowAlphaStored;
    /// <summary>그림자 색. <c>clNone</c>(기본)이면 검정.</summary>
    property ShadowColor: TColor read FShadowColor write SetShadowColor default clNone;
    /// <summary>그림자 가로 치우침(96DPI 논리값). 기본 2.</summary>
    property ShadowOffsetX: Integer read FShadowOffsetX write SetShadowOffsetX default 2;
    /// <summary>그림자 세로 치우침(96DPI 논리값). 기본 3.</summary>
    property ShadowOffsetY: Integer read FShadowOffsetY write SetShadowOffsetY default 3;
  end;

  /// <summary>보드에 놓이는 카드 한 장.</summary>
  TKanbanCard = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FData: TObject;
    FHtml: string;
    FKey: string;
    FLane: string;
    FTag: NativeInt;
    FText: string;
    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetHtml(const AValue: string);
    procedure SetLane(const AValue: string);
    procedure SetText(const AValue: string);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    /// <summary>이 카드를 담고 있는 열. 컬렉션 소유자를 거슬러 찾는다.</summary>
    /// <returns>소속 열. 아직 어디에도 담기지 않았으면 nil.</returns>
    function  Column: TKanbanColumn;

    /// <summary>
    ///   앱이 매달아 두는 객체 참조. 화면에는 나오지 않는다.
    /// </summary>
    /// <remarks>
    ///   <para>도메인 객체(주문·작업·환자 등)를 그대로 걸어 두는 자리다. <c>Tag</c> 가 정수
    ///   하나뿐이라 캐스팅으로 억지로 쓰던 것을 대신한다.</para>
    ///   <para>주의: <b>컨트롤은 이 객체를 소유하지 않는다</b> — 해제는 앱 몫이다. 카드가 지워질 때
    ///   함께 정리하려면 <see cref="TKanban.OnCardRemoved"/> 에서 하면 된다(그 시점에는
    ///   카드가 아직 살아 있어 이 값을 읽을 수 있다).</para>
    ///   <para>주의: 객체는 <c>.dfm</c> 에 담을 수 없으므로 <b>published 가 아니다</b> — 코드로만 지정한다.</para>
    /// </remarks>
    property Data: TObject read FData write FData;

  published
    /// <summary>카드 제목(굵게 그려지는 첫 줄).</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>카드 바탕색. <c>clNone</c>(기본)이면 테마 색을 쓴다.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   이 카드에 그릴 HTML. 비어 있으면 <see cref="TKanban.CardTemplate"/> 을 쓰고,
    ///   그것도 비어 있으면 <see cref="Caption"/>·<see cref="Text"/> 두 줄로 그린다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>HTML 엔진은 앱이 링크할 때만 붙는다</b> — <c>FBHtml</c> 을 쓰지 않는 앱에서는
    ///   태그를 걷어낸 글자만 나온다(빈 카드가 되지는 않는다). 컨트롤 패키지가 litehtml 에
    ///   의존하지 않게 하려는 것이며, 이 방식은 <c>TInfoBar</c> 등에서 쓰던 것과 같다.
    /// </remarks>
    property Html: string read FHtml write SetHtml;
    /// <summary>
    ///   카드 식별자. 저장·복원이나 외부 데이터와 짝을 맞출 때 쓴다.
    /// </summary>
    /// <remarks>주의: <b>제목으로 카드를 식별하지 말 것</b> — 제목은 사용자가 고치고 번역도 된다.</remarks>
    property Key: string read FKey write FKey;
    /// <summary>
    ///   이 카드가 속한 가로 그룹(스윔레인)의 <see cref="TKanbanLane.Key"/>.
    /// </summary>
    /// <remarks>주의: <c>Lanes</c> 가 비어 있으면 이 값은 무시된다. 값이 어느 레인과도 맞지 않으면
    ///   <b>첫 레인</b>에 놓인다 — 카드가 화면에서 사라지지 않게 하기 위함이다.</remarks>
    property Lane: string read FLane write SetLane;
    /// <summary>사용자 값. 컨트롤은 해석하지 않는다.</summary>
    property Tag: NativeInt read FTag write FTag default 0;
    /// <summary>제목 아래에 작은 글씨로 붙는 본문(담당자·기한 등).</summary>
    property Text: string read FText write SetText;
  end;

  /// <summary>한 열이 담고 있는 카드 목록.</summary>
  TKanbanCards = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TKanbanCard;
    procedure SetItem(AIndex: Integer; AValue: TKanbanCard);
  protected
    { 주의: <c>TCollection</c> 에는 밖에서 걸 수 있는 변경 이벤트가 없다 — <c>Update</c> 를
      재정의해 보드에 알리는 것이 유일한 경로다. 이것을 빠뜨리면 <b>런타임에 카드를 더해도
      화면이 그대로</b>다(컴파일은 통과한다).
      주의: 이 통지는 <b>항목이 아직 다 만들어지기 전에도</b> 온다 — 항목 생성자의
      <c>inherited</c> 안에서 삽입이 일어나기 때문이다. 그래서 <c>TKanbanColumn</c> 은
      <c>Cards</c> 를 <c>inherited</c> <b>앞에서</b> 만든다. }
    procedure Update(AItem: TCollectionItem); override;
    { 주의: 카드가 <b>빠져나가는 순간</b>을 잡는다 — 여기라야 컬렉션을 직접 조작한 경로
      (<c>Card.Free</c>·<c>Cards.Clear</c>)까지 알림이 온다. }
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    /// <summary>이 컬렉션이 얹혀 있는 보드. 아직 붙지 않았으면 nil.</summary>
    function  Board: TKanban;

    constructor Create(AOwner: TPersistent);

    /// <summary>카드를 끝에 추가한다.</summary>
    /// <param name="ACaption">카드 제목.</param>
    /// <param name="AText">본문(선택).</param>
    /// <param name="ALane">놓을 레인 키(선택). 레인을 쓰지 않으면 비워 둔다.</param>
    /// <returns>추가된 카드.</returns>
    function  Add(const ACaption: string; const AText: string = '';
      const ALane: string = ''): TKanbanCard; overload;

    /// <summary>인덱스로 카드을(를) 얻는다(기본 프로퍼티).</summary>
    /// <param name="AIndex">0 부터의 인덱스.</param>
    property Items[AIndex: Integer]: TKanbanCard read GetItem write SetItem; default;
  end;

  /// <summary>보드의 세로 열 하나(= 작업 단계).</summary>
  TKanbanColumn = class(TCollectionItem)
  private
    FCaption: string;
    FCards: TKanbanCards;
    FCollapsed: Boolean;
    FColor: TColor;
    FData: TObject;
    FKey: string;
    FTag: NativeInt;
    FWipLimit: Integer;
    procedure SetCaption(const AValue: string);
    procedure SetCards(AValue: TKanbanCards);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetColor(AValue: TColor);
    procedure SetWipLimit(AValue: Integer);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>WIP 한계를 넘었는지. 한계가 0(무제한)이면 언제나 False.</summary>
    /// <returns>넘었으면 True — 머리글의 개수를 경고색으로 그린다.</returns>
    function  IsOverWip: Boolean;

    /// <summary>
    ///   앱이 매달아 두는 객체 참조. 화면에는 나오지 않는다.
    /// </summary>
    /// <remarks>
    ///   <para>도메인 객체(주문·작업·환자 등)를 그대로 걸어 두는 자리다. <c>Tag</c> 가 정수
    ///   하나뿐이라 캐스팅으로 억지로 쓰던 것을 대신한다.</para>
    ///   <para>주의: <b>컨트롤은 이 객체를 소유하지 않는다</b> — 해제는 앱 몫이다. 카드가 지워질 때
    ///   함께 정리하려면 <see cref="TKanban.OnCardRemoved"/> 에서 하면 된다(그 시점에는
    ///   카드가 아직 살아 있어 이 값을 읽을 수 있다).</para>
    ///   <para>주의: 객체는 <c>.dfm</c> 에 담을 수 없으므로 <b>published 가 아니다</b> — 코드로만 지정한다.</para>
    /// </remarks>
    property Data: TObject read FData write FData;

  published
    /// <summary>열 머리글 문구.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>이 열의 카드 목록.</summary>
    property Cards: TKanbanCards read FCards write SetCards;
    /// <summary>접힘. 접으면 좁은 띠로 줄고 제목을 세로로 적는다.</summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    /// <summary>
    ///   이 열의 기준색. <c>clNone</c>(기본)이면 테마 색을 쓴다.
    /// </summary>
    /// <remarks>
    ///   주의: 머리글은 이 색으로 칠하고, <b>본문은 같은 색을 옅게(알파)</b> 깐다 — 색 하나로
    ///   열 전체가 구분된다. 배경을 통째로 다르게 그리려면
    ///   <see cref="TKanban.OnDrawColumn"/> 을 쓴다.
    /// </remarks>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>열 식별자(카드 이동을 기록·복원할 때 쓴다).</summary>
    property Key: string read FKey write FKey;
    /// <summary>사용자 정수 값(VCL 관례). 컨트롤은 해석하지 않는다.</summary>
    property Tag: NativeInt read FTag write FTag default 0;
    /// <summary>
    ///   동시 진행 한계(WIP). 0(기본)이면 제한 없음.
    /// </summary>
    /// <remarks>주의: 한계를 넘어도 <b>이동을 막지 않는다</b> — 표시만 한다. 막을지는 앱이
    ///   <see cref="TKanban.OnCardMoving"/> 에서 정한다. 칸반에서 한계 초과는 "금지"가 아니라
    ///   "지금 여기가 막혀 있다"는 신호이기 때문이다.</remarks>
    property WipLimit: Integer read FWipLimit write SetWipLimit default 0;
  end;

  /// <summary>보드의 열 목록.</summary>
  TKanbanColumns = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TKanbanColumn;
    procedure SetItem(AIndex: Integer; AValue: TKanbanColumn);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>이 컬렉션이 얹혀 있는 보드. 아직 붙지 않았으면 nil.</summary>
    function  Board: TKanban;

    constructor Create(AOwner: TPersistent);

    /// <summary>열을 끝에 추가한다.</summary>
    /// <param name="ACaption">머리글 문구.</param>
    /// <param name="AKey">열 식별자(선택).</param>
    /// <param name="AWipLimit">동시 진행 한계(선택, 0=무제한).</param>
    /// <returns>추가된 열.</returns>
    function  Add(const ACaption: string; const AKey: string = '';
      AWipLimit: Integer = 0): TKanbanColumn; overload;

    /// <summary>키로 열을 찾는다.</summary>
    /// <param name="AKey">찾을 <see cref="TKanbanColumn.Key"/>.</param>
    /// <returns>찾은 열. 없으면 nil.</returns>
    function  FindByKey(const AKey: string): TKanbanColumn;

    /// <summary>인덱스로 열을(를) 얻는다(기본 프로퍼티).</summary>
    /// <param name="AIndex">0 부터의 인덱스.</param>
    property Items[AIndex: Integer]: TKanbanColumn read GetItem write SetItem; default;
  end;

  /// <summary>가로 그룹(스윔레인) 하나.</summary>
  TKanbanLane = class(TCollectionItem)
  private
    FCaption: string;
    FColor: TColor;
    FData: TObject;
    FKey: string;
    FTag: NativeInt;
    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;

    /// <summary>
    ///   앱이 매달아 두는 객체 참조. 화면에는 나오지 않는다.
    /// </summary>
    /// <remarks>
    ///   <para>도메인 객체(주문·작업·환자 등)를 그대로 걸어 두는 자리다. <c>Tag</c> 가 정수
    ///   하나뿐이라 캐스팅으로 억지로 쓰던 것을 대신한다.</para>
    ///   <para>주의: <b>컨트롤은 이 객체를 소유하지 않는다</b> — 해제는 앱 몫이다. 카드가 지워질 때
    ///   함께 정리하려면 <see cref="TKanban.OnCardRemoved"/> 에서 하면 된다(그 시점에는
    ///   카드가 아직 살아 있어 이 값을 읽을 수 있다).</para>
    ///   <para>주의: 객체는 <c>.dfm</c> 에 담을 수 없으므로 <b>published 가 아니다</b> — 코드로만 지정한다.</para>
    /// </remarks>
    property Data: TObject read FData write FData;
  published
    /// <summary>레인 머리글 문구(보드 왼쪽에 세로로 놓인다).</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   레인 <b>띠 색</b>. <c>clNone</c>(기본)이면 홀수 레인만 테마의 옅은 배경으로 칠한다.
    /// </summary>
    /// <remarks>주의: 이 값은 <b>캡션 글자색이 아니다</b> — 띠를 칠하고, 캡션은 언제나 테마의
    ///   보조 글자색으로 그린다.</remarks>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>레인 식별자 — 카드의 <see cref="TKanbanCard.Lane"/> 이 이 값을 가리킨다.</summary>
    property Key: string read FKey write FKey;
    /// <summary>사용자 정수 값(VCL 관례). 컨트롤은 해석하지 않는다.</summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>보드의 레인 목록. 비어 있으면 스윔레인을 쓰지 않는 평범한 보드가 된다.</summary>
  TKanbanLanes = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TKanbanLane;
    procedure SetItem(AIndex: Integer; AValue: TKanbanLane);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>이 컬렉션이 얹혀 있는 보드. 아직 붙지 않았으면 nil.</summary>
    function  Board: TKanban;

    constructor Create(AOwner: TPersistent);

    /// <summary>레인을 끝에 추가한다.</summary>
    /// <param name="ACaption">머리글 문구.</param>
    /// <param name="AKey">레인 식별자. 비우면 <paramref name="ACaption"/> 을 그대로 쓴다.</param>
    /// <returns>추가된 레인.</returns>
    function  Add(const ACaption: string; const AKey: string = ''): TKanbanLane; overload;

    /// <summary>키로 레인 인덱스를 찾는다.</summary>
    /// <param name="AKey">찾을 <see cref="TKanbanLane.Key"/>.</param>
    /// <returns>인덱스. 없으면 -1.</returns>
    function  IndexOfKey(const AKey: string): Integer;

    /// <summary>인덱스로 레인을(를) 얻는다(기본 프로퍼티).</summary>
    /// <param name="AIndex">0 부터의 인덱스.</param>
    property Items[AIndex: Integer]: TKanbanLane read GetItem write SetItem; default;
  end;

  /// <summary>카드 하나를 알리는 이벤트.</summary>
  TKanbanCardEvent = procedure(ASender: TObject; ACard: TKanbanCard) of object;

  /// <summary>
  ///   카드 이동 한 건의 전모 — 어디서 어디로, 몇 번째에서 몇 번째로.
  /// </summary>
  /// <remarks>
  ///   주의: 인자를 하나씩 늘어놓지 않고 레코드로 묶는다 — <b>열만</b> 넘기면 같은 칸 안에서
  ///   순서만 바뀔 때 <c>From = To</c> 라 앱이 "무언가 바뀌었다"까지만 안다.
  ///   서버에 순서를 저장하거나 되돌리기를 만들려면 <b>이전 자리</b>가 있어야 한다.
  ///   나중에 항목이 늘어도 이벤트 시그니처가 다시 깨지지 않는다.
  /// </remarks>
  TKanbanMoveInfo = record
    /// <summary>옮기는 카드.</summary>
    Card: TKanbanCard;
    /// <summary>떠나는 열. 새로 만들어져 아직 어디에도 없었으면 nil.</summary>
    FromColumn: TKanbanColumn;
    /// <summary>도착할 열.</summary>
    ToColumn: TKanbanColumn;
    /// <summary>떠나는 레인 키. 레인을 쓰지 않으면 빈 문자열.</summary>
    FromLane: string;
    /// <summary>도착할 레인 키.</summary>
    ToLane: string;
    /// <summary>떠나기 전 그 칸에서의 자리(0부터). 알 수 없으면 -1.</summary>
    FromIndex: Integer;
    /// <summary>도착할 자리(0부터). -1 이면 맨 끝.</summary>
    ToIndex: Integer;

    /// <summary>같은 열·같은 레인 안에서 <b>순서만</b> 바뀌는 이동인지.</summary>
    /// <returns>순서 변경이면 True.</returns>
    /// <remarks>열이 바뀌는 것과 순서가 바뀌는 것은 앱에서 대개 다른 일이다(전자는 상태 전이,
    ///   후자는 우선순위 조정) — 그것을 매번 손으로 비교하지 않게 여기서 답한다.</remarks>
    function IsReorder: Boolean;
  end;

  /// <summary>카드를 옮기기 <b>직전</b>에 묻는 이벤트. 막으려면 <c>AAllow := False</c>.</summary>
  TKanbanCardMovingEvent = procedure(ASender: TObject; const AInfo: TKanbanMoveInfo;
    var AAllow: Boolean) of object;

  /// <summary>
  ///   카드를 지우거나 새로 만들기 <b>직전</b>에 묻는 이벤트. 막으려면 <c>AAllow := False</c>.
  /// </summary>
  TKanbanCardAllowEvent = procedure(ASender: TObject; ACard: TKanbanCard;
    var AAllow: Boolean) of object;

  /// <summary>
  ///   내장 UI 의 몸짓을 앱이 <b>가로채는</b> 이벤트. <c>AHandled := True</c> 로 두면
  ///   컨트롤은 그 뒤로 아무것도 하지 않는다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>끄기(스위치)와 가로채기는 다른 일이다.</b> <c>AllowCardEdit := False</c> 는
  ///   "이 보드에서는 이름을 못 고친다"이고, <c>OnEditRequest</c> 는 "고치기는 하되
  ///   <b>내 대화상자로</b> 고친다"이다. 스위치만 있으면 앱은 기능을 끄고 자기 UI 를 처음부터
  ///   다시 붙여야 하는데, 그러면 키보드·포커스 같은 것까지 두 벌이 된다.
  /// </remarks>
  TKanbanRequestEvent = procedure(ASender: TObject; ACard: TKanbanCard;
    var AHandled: Boolean) of object;

  /// <summary>
  ///   [+] 를 눌렀을 때 앱이 가로채는 이벤트. <c>AHandled := True</c> 면 내장 추가를 건너뛴다.
  /// </summary>
  TKanbanAddRequestEvent = procedure(ASender: TObject; AColumn: TKanbanColumn;
    const ALane: string; var AHandled: Boolean) of object;

  /// <summary>카드 제목을 고쳐 쓴 뒤에 알리는 이벤트.</summary>
  TKanbanCardEditedEvent = procedure(ASender: TObject; ACard: TKanbanCard;
    const AOldCaption: string) of object;

  /// <summary>카드를 옮긴 <b>뒤</b>에 알리는 이벤트. <c>ToIndex</c> 는 실제로 앉은 자리다.</summary>
  TKanbanCardMovedEvent = procedure(ASender: TObject; const AInfo: TKanbanMoveInfo) of object;

  /// <summary>
  ///   열 <b>본문 배경</b>을 앱이 직접 그리고 싶을 때 쓰는 이벤트.
  /// </summary>
  /// <remarks>
  ///   주의: <c>AHandled := True</c> 로 두면 기본 배경(틴트·구분선)을 <b>건너뛴다</b>.
  ///   <c>ARect</c> 는 머리글 아래 열 본문 전체이며, 카드는 이 위에 그려진다.
  /// </remarks>
  TKanbanDrawColumnEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    AColumn: TKanbanColumn; const ARect: TRect; var AHandled: Boolean) of object;

  /// <summary>카드 오른쪽 위에 붙는 단추.</summary>
  TKanbanCardButton = (
    kcbEdit,           /// (…) 고치기
    kcbDelete          /// (×) 지우기
  );
  /// <summary>카드에 그릴 단추의 조합. 빈 집합이면 아무 단추도 그리지 않는다.</summary>
  TKanbanCardButtons = set of TKanbanCardButton;

  /// <summary>카드 단추를 언제 그릴지.</summary>
  TKanbanCardButtonStyle = (
    kbsNone,           /// 그리지 않는다
    kbsHover,          /// 마우스를 올린 카드에만 (기본)
    kbsSelected,       /// 고른 카드에만
    kbsAll             /// 모든 카드에 항상
  );

  /// <summary>카드가 지금 어떤 상태로 그려지는지.</summary>
  TKanbanCardState = (
    kcsSelected,
    kcsHovered,        { 마우스가 올라와 있다 }
    kcsDragged,        { 끌고 있는 카드의 <b>원래 자리</b>(흐리게 남는 쪽) }
    kcsFloating,       { 커서에 붙어 떠 있는 실물 }
    kcsFlying          { 놓은 뒤 목표 자리로 날아가는 중 }
  );
  /// <summary>카드 상태의 조합. 한 카드가 여러 상태를 동시에 가질 수 있다(예: 고른 채 끌기).</summary>
  TKanbanCardStates = set of TKanbanCardState;

  /// <summary>
  ///   카드를 앱이 <b>직접 그리는</b> 이벤트(OwnerDraw). <c>AHandled := True</c> 면 기본 그리기를
  ///   건너뛴다.
  /// </summary>
  /// <remarks>
  ///   주의: 제자리 카드·뜬 카드·날아가는 카드가 <b>모두 이 훅을 지난다</b> — 상태는
  ///   <c>AState</c> 로 구분한다. 세 경우를 따로 그리게 두면 한 곳만 고쳐지는 날이 온다.
  ///   주의: 그림자·배경까지 전부 앱 몫이 된다. 모양만 조금 바꿀 거면
  ///   <see cref="TKanbanCard.Html"/> 나 <see cref="TKanban.CardTemplate"/> 이 더 싸다.
  /// </remarks>
  TKanbanDrawCardEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    ACard: TKanbanCard; const ARect: TRect; AState: TKanbanCardStates;
    var AHandled: Boolean) of object;

  /// <summary>카드에 그릴 HTML 을 앱이 만들어 주는 이벤트.</summary>
  TKanbanGetHtmlEvent = procedure(ASender: TObject; ACard: TKanbanCard;
    var AHtml: string) of object;

  /// <summary><see cref="TKanbanGetHtmlEvent"/> 와 같은 인자의 익명 메서드 — <see cref="MapEvent"/> 로 건다.</summary>
  TKanbanGetHtmlProc = reference to procedure(ASender: TObject; ACard: TKanbanCard;
    var AHtml: string);

  /// <summary>
  ///   칸반(워크플로) 보드. 열은 단계, 카드는 일감이며, 카드를 끌어 다른 열·레인으로 옮긴다.
  /// </summary>
  /// <remarks>
  ///   <para>가장 단순한 쓰임은 열 셋과 카드 몇 장이다.
  ///   <code>
  ///   Kanban.Columns.Add('할 일');
  ///   Kanban.Columns.Add('진행 중', 'doing', 2);   // WIP 한계 2
  ///   Kanban.Columns.Add('완료');
  ///   Kanban.Columns[0].Cards.Add('로그인 화면', '이서연');
  ///   </code></para>
  ///
  ///   <para>가로 그룹이 필요하면 <c>Lanes</c> 를 채우고 카드의 <c>Lane</c> 에 그 키를 적는다.
  ///   주의: <b>레인을 비워 두면 레인 머리글도 그리지 않는다</b> — 평범한 보드로 동작한다.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TKanban = class(TScrollControl, IPrintable, IAccessibleControl)
  private
    FAllowDrag: Boolean;
    FCardGap: Integer;
    FCardHeight: Integer;
    FCardStyle: TKanbanCardStyle;
    FCardTemplate: string;
    FColumnGap: Integer;
    FColumnWidth: Integer;
    FColumns: TKanbanColumns;
    FHeaderHeight: Integer;
    FLaneHeaderWidth: Integer;
    FLanes: TKanbanLanes;
    FAllowCardEdit: Boolean;
    FAllowCardDelete: Boolean;
    FCardButtons: TKanbanCardButtons;
    FCardButtonStyle: TKanbanCardButtonStyle;
    FHoverButton: TKanbanCardButton;
    FHoverCard: TKanbanCard;
    FHoverOnButton: Boolean;
    FSelected: TKanbanCard;
    FShowAddButton: Boolean;
    FShowCardCount: Boolean;

    { 인라인 제목 편집 — 트리뷰의 노드 편집과 같은 장치(TEdit 하나를 재사용). }
    FCardEditor: TEdit;
    FEditCard: TKanbanCard;

    { 드래그 상태 — 누른 카드와 놓일 자리. }
    FSuppressCardRemoving: Integer;   // 0 보다 크면 카드가 빠져도 「지워졌다」로 치지 않는다(열 사이 이동 등)
    FDragCard: TKanbanCard;
    FDragging: Boolean;
    FDragStartX: Integer;
    FDragStartY: Integer;
    FDropColumn: Integer;
    FDropIndex: Integer;
    FDropLane: Integer;

    { 끌고 있는 카드의 <b>실물</b>. 커서에 1:1 로 붙는다 — 여기에는 이징을 넣지 않는다. }
    FDragGrabX: Integer;      // 카드 안에서 집은 지점(카드 좌표) — 커서에 붙는 기준
    FDragGrabY: Integer;
    FDragOrigin: TRect;       // 집었을 때의 자리 — 크기를 얻는 용도(위치는 매번 다시 잰다)
    FDragRect: TRect;         // 지금 떠 있는 자리
    FDragScale: Single;       // 집을 때 살짝 커지는 배율(1.0 ~ 1.04)

    { 놓은 뒤 날아가는 카드 — 안착과 되돌아가기가 같은 장치를 쓴다. }
    FFlyActive: Boolean;
    FFlyCard: TKanbanCard;
    FFlyFrom: TRect;
    FFlyRect: TRect;
    FFlyTo: TRect;

    { 배치 결과 — Layout 이 채우고 Paint·히트테스트가 읽는다(픽셀). }
    FLaneTop: TArray<Integer>;
    FLaneHeight: TArray<Integer>;

    FPrintColsPerPage: Integer;

    FOnCardClick: TKanbanCardEvent;
    FOnCardDblClick: TKanbanCardEvent;
    FOnCardMoved: TKanbanCardMovedEvent;
    FOnCardMoving: TKanbanCardMovingEvent;
    FOnAddRequest: TKanbanAddRequestEvent;
    FOnDeleteRequest: TKanbanRequestEvent;
    FOnEditRequest: TKanbanRequestEvent;
    FOnCardAdded: TKanbanCardEvent;
    FOnCardRemoved: TKanbanCardEvent;
    FOnCardAdding: TKanbanCardAllowEvent;
    FOnCardDeleting: TKanbanCardAllowEvent;
    FOnCardEdited: TKanbanCardEditedEvent;
    FOnDrawCard: TKanbanDrawCardEvent;
    FOnDrawColumn: TKanbanDrawColumnEvent;
    FOnGetCardHtml: TKanbanGetHtmlEvent;

    procedure CardEditorExit(ASender: TObject);
    procedure CardEditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure SetAllowDrag(AValue: Boolean);
    procedure SetCardGap(AValue: Integer);
    procedure SetCardHeight(AValue: Integer);
    procedure SetCardStyle(AValue: TKanbanCardStyle);
    procedure SetCardTemplate(const AValue: string);
    procedure StyleChanged(ASender: TObject);
    { 카드에 실제로 그릴 HTML — Html → CardTemplate(치환) → 빈 문자열 순으로 고른다. }
    function  CardHtmlOf(ACard: TKanbanCard): string;
    procedure SetColumnGap(AValue: Integer);
    procedure SetColumns(AValue: TKanbanColumns);
    procedure SetColumnWidth(AValue: Integer);
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetLaneHeaderWidth(AValue: Integer);
    procedure SetLanes(AValue: TKanbanLanes);
    procedure SetCardButtons(AValue: TKanbanCardButtons);
    procedure SetCardButtonStyle(AValue: TKanbanCardButtonStyle);
    procedure SetShowAddButton(AValue: Boolean);
    procedure SetShowCardCount(AValue: Boolean);
    function  IsColumnsStored: Boolean;
    function  IsLanesStored: Boolean;
  protected
    function  ArrowKeysMoveSelection: Boolean; override;
    { 레인별 높이·y 를 다시 잰다. 레인이 없으면 레인 하나짜리로 취급한다. }
    procedure Layout;
    function  LaneCount: Integer;
    function  LaneOfCard(ACard: TKanbanCard): Integer;
    function  CardsInCell(AColumn: TKanbanColumn; ALane: Integer): TArray<TKanbanCard>;
    function  ColumnLeft(AIndex: Integer): Integer;
    function  ColumnWidthOf(AIndex: Integer): Integer;
    function  CardRectOf(AColumnIndex, ALane, ASlot: Integer): TRect;
    { 같은 칸을 <b>클라이언트 좌표</b>로. 스크롤·머리글 보정이 한 곳에만 있게 한다. }
    function  CardClientRect(AColumnIndex, ALane, ASlot: Integer): TRect;
    { 주의: 내용 ↔ 클라이언트 변환의 <b>유일한 원천</b>. 그리는 쪽과 맞히는 쪽이 각자 식을
      쓰면 부호 하나가 어긋나도 컴파일은 통과하고 <b>일부 카드만 잡히는</b> 상태가 된다
      (머리글 높이의 부호가 반대면 정확히 카드 한 칸씩 밀려 잡힌다). }
    function  ContentOffset: TPoint;
    function  ContentToClient(const ARect: TRect): TRect;
    function  ClientToContent(AX, AY: Integer): TPoint;
    function  SlotOfCard(ACard: TKanbanCard; out AColumnIndex, ALane, ASlot: Integer): Boolean;
    { 카드 한 장을 그린다 — 제자리·뜬 카드·날아가는 카드가 <b>같은 렌더</b>를 쓴다. }
    procedure DrawCard(ACard: TKanbanCard; const ARect: TRect; AState: TKanbanCardStates;
      AAlpha: Single; AShadow: Boolean);
    { 놓은 카드를 목표 자리로 날려 보낸다(거부됐으면 제자리로). }
    procedure FlyTo(ACard: TKanbanCard; const AFrom, ATo: TRect);
    function  BoardLeft: Integer;
    { 주의: <b>두 가지 물음을 <c>AForDrop</c> 으로 가른다</b> — "어느 카드 위인가"(선택)와
      "어느 자리에 끼울까"(드롭)는 경계가 다르다. 드롭은 카드 <b>가운데</b>가 경계이고,
      선택은 카드 <b>몸통</b> 안이어야 한다. 하나로 두면 드롭 경계에 맞추는 순간 선택이
      깨져 <b>카드 아래쪽 절반을 누르면 안 잡힌다</b>. }
    procedure HitTestCell(AX, AY: Integer; out AColumn, ALane, ASlot: Integer;
      AForDrop: Boolean = False);
    { 열 머리글의 [+] 단추 자리. 안 그리는 상태면 빈 사각형. }
    function  AddButtonRect(AColumnIndex: Integer): TRect;
    function  AddButtonAt(AX, AY: Integer): Integer;
    { 카드 오른쪽 위 단추 자리(클라이언트 좌표). 오른쪽부터 ×, … 순으로 놓인다. }
    function  CardButtonRect(const ACardRect: TRect; AButton: TKanbanCardButton): TRect;
    function  ShouldShowButtons(ACard: TKanbanCard): Boolean;
    { 그 자리에 단추가 있으면 True 와 종류를 돌려준다. }
    function  CardButtonAt(AX, AY: Integer; ACard: TKanbanCard;
      out AButton: TKanbanCardButton): Boolean;
    procedure UpdateHover(AX, AY: Integer);
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure UpdateContentSize;
    procedure DoCardClick(ACard: TKanbanCard); virtual;
    procedure DoCardMoved(const AInfo: TKanbanMoveInfo); virtual;
    function  DoCardMoving(const AInfo: TKanbanMoveInfo): Boolean; virtual;
    procedure DblClick; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>화살표 키를 받으려면 대화상자 키 처리에서 가져와야 합니다.</summary>
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    /// <summary>
    ///   선택을 <c>ADeltaCol</c>·<c>ADeltaRow</c> 만큼 옮깁니다(열/카드 순서 기준).
    /// </summary>
    /// <remarks>
    ///   주의: <b>카드 사이를 키보드로 옮기는 길이다.</b> 이것이 없으면 F2·Delete 는 마우스로
    ///   카드를 고른 뒤에만 쓸 수 있다.
    ///   <para>접힌 열은 건너뛴다 — 화면에 카드가 없는 열에 선택을 놓으면 어디로 갔는지
    ///   알 수 없다.</para>
    /// </remarks>
    /// <param name="ADeltaCol">-1 왼쪽 열, +1 오른쪽 열, 0 유지.</param>
    /// <param name="ADeltaRow">-1 위 카드, +1 아래 카드, 0 유지.</param>
    procedure MoveCardSelection(ADeltaCol, ADeltaRow: Integer);
    /// <summary>카드를 선택 상태로 만들고 다시 그립니다(이벤트도 발생시킵니다).</summary>
    /// <remarks>
    ///   주의: 마우스 클릭 경로와 키보드 경로가 <b>같은 일</b>을 하도록 한 곳에 모은다 —
    ///   <c>FSelected</c> 를 직접 대입하지 않는다.
    /// </remarks>
    /// <param name="ACard">선택할 카드. <c>nil</c> 이면 선택을 지웁니다.</param>
    procedure SetSelectedCard(ACard: TKanbanCard);
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure Resize; override;

    /// <summary>UIA 요소 Id 를 열·레인·슬롯으로 되푼다.</summary>
    /// <remarks>
    ///   주의: <b>Id 를 만드는 규칙과 되푸는 규칙이 한 유닛 안에 마주 보고 있어야 한다.</b>
    ///   칸반의 Id 는 <c>(열+1)*1000000 + (레인+1)*10000 + (슬롯+1)</c> 로 짜여 있다 —
    ///   목록 인덱스를 그대로 Id 로 쓰는 다른 컨트롤과 달리 <b>세 계층이 한 번호 공간</b>에
    ///   들어가야 하기 때문이다. 상한은 열 2147 · 레인 99 · 셀당 카드 9999 이며, 넘어서는
    ///   보드는 실제로 쓰이지 않는다(넘으면 조회가 <c>False</c> 를 돌려 조용히 무시된다).
    /// </remarks>
    /// <param name="AId">되풀 Id.</param>
    /// <param name="AColumn">열 인덱스.</param>
    /// <param name="ALane">레인 인덱스. 열 요소면 -1.</param>
    /// <param name="ASlot">셀 안 슬롯. 열·레인 요소면 -1.</param>
    /// <returns>범위 안의 유효한 Id 면 True.</returns>
    function  DecodeUIAId(AId: Integer; out AColumn, ALane, ASlot: Integer): Boolean; virtual;

    /// <summary>스크린 리더가 읽을 카드 이름을 고릅니다(제목 → 본문 첫 줄 → 키).</summary>
    /// <remarks>
    ///   주의: 이름이 비면 스크린 리더는 <b>"목록 항목"</b> 이라고만 읽어 카드를 서로 구분할 수
    ///   없다. 제목이 없는 카드(본문만 쓰는 보드)가 드물지 않으므로 폴백을 둔다.
    /// </remarks>
    /// <param name="ACard">이름을 물을 카드.</param>
    /// <returns>읽어 줄 이름. 셋 다 비었으면 빈 문자열.</returns>
    function  UIACardName(ACard: TKanbanCard): string; virtual;

    /// <summary>UIA 요소 Id 가 가리키는 카드를 돌려줍니다.</summary>
    /// <param name="AId">카드 요소의 Id. 열·레인 Id 면 <c>nil</c>.</param>
    /// <returns>해당 카드. 없으면 <c>nil</c>.</returns>
    function  UIACardOf(AId: Integer): TKanbanCard; virtual;

    // IAccessibleControl — 열(urGroup) → 레인(urGroup) → 카드(urListItem) 3계층.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIASelectionKey: NativeInt; override;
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
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>고치던 카드의 제목을 확정한다(명령이 돌기 전). <see cref="Vcl.Base.Controls.TControl.FinishEdit"/> 참조.</summary>
    function  FinishEdit: Boolean; override;

    /// <summary>카드가 컬렉션에서 빠지기 직전에 컬렉션이 부른다(내부용).</summary>
    /// <param name="ACard">빠질 카드. 아직 살아 있다.</param>
    procedure CardRemoving(ACard: TKanbanCard);

    /// <summary>
    ///   배치를 다시 재고 화면을 갱신한다. 컬렉션이 바뀌면 <b>자동으로</b> 불린다.
    /// </summary>
    /// <remarks>카드의 값을 컬렉션 밖에서(예: 직접 필드를 만져) 바꿨을 때만 손으로 부른다.</remarks>
    procedure BoardChanged;

    /// <summary>열과 카드를 모두 지운다.</summary>
    procedure Clear;

    /// <summary>
    ///   열에 카드를 새로 만든다. <see cref="OnCardAdding"/> 이 막으면 만들지 않는다.
    /// </summary>
    /// <param name="AColumn">담을 열.</param>
    /// <param name="ACaption">제목.</param>
    /// <param name="ALane">놓을 레인 키(선택).</param>
    /// <returns>만들어진 카드. 막혔으면 nil.</returns>
    /// <remarks>주의: <see cref="OnCardAdding"/> 은 <b>아직 컬렉션에 없는</b> 카드를 넘긴다 —
    ///   제목만 보고 판단할 수 있게 하기 위함이며, 막으면 그 자리에서 버린다.</remarks>
    function  AddCard(AColumn: TKanbanColumn; const ACaption: string;
      const ALane: string = ''): TKanbanCard;

    /// <summary>
    ///   카드를 지운다. <see cref="OnCardDeleting"/> 이 막으면 지우지 않는다.
    /// </summary>
    /// <param name="ACard">지울 카드.</param>
    /// <returns>실제로 지웠으면 True.</returns>
    function  DeleteCard(ACard: TKanbanCard): Boolean;

    /// <summary>
    ///   카드 제목을 그 자리에서 고쳐 쓰게 한다(인라인 편집기를 띄운다).
    /// </summary>
    /// <param name="ACard">고칠 카드.</param>
    /// <remarks>주의: <see cref="AllowCardEdit"/> 가 꺼져 있으면 아무 일도 하지 않는다.
    ///   본문·색·기한처럼 제목 밖의 값은 <see cref="OnCardDblClick"/> 에서 앱이 대화상자를
    ///   띄워 다루는 자리다 — 보드가 모든 필드를 알 수는 없다.</remarks>
    procedure BeginCardEdit(ACard: TKanbanCard);

    /// <summary>인라인 편집을 끝낸다.</summary>
    /// <param name="AAccept">True 면 고친 제목을 적용한다.</param>
    procedure EndCardEdit(AAccept: Boolean);

    /// <summary>
    ///   보드 전체에서 <see cref="TKanbanCard.Key"/> 로 카드를 찾는다.
    /// </summary>
    /// <param name="AKey">찾을 키. 빈 문자열이면 nil 을 돌려준다.</param>
    /// <returns>찾은 카드. 없으면 nil.</returns>
    /// <remarks>
    ///   주의: <b>키의 고유성은 강제하지 않는다</b> — 데이터를 채워 넣는 중간에는 잠깐 겹칠 수
    ///   있고, 그때마다 예외를 내면 로딩이 통째로 막힌다. 겹치면 <b>처음 찾은 것</b>을 돌려주므로
    ///   고유하게 유지하는 것은 앱의 몫이다.
    ///   주의: 제목(<c>Caption</c>)으로 찾지 말 것 — 사용자가 고치고 번역도 된다.
    /// </remarks>
    function  FindCard(const AKey: string): TKanbanCard;

    /// <summary>그 자리의 카드를 돌려준다.</summary>
    /// <param name="AX">클라이언트 좌표 X.</param>
    /// <param name="AY">클라이언트 좌표 Y.</param>
    /// <returns>카드. 빈자리면 nil.</returns>
    function  CardAt(AX, AY: Integer): TKanbanCard;

    /// <summary>
    ///   카드를 다른 열·레인·자리로 옮긴다. 사용자가 끌어 옮긴 것과 <b>같은 경로</b>를 지난다.
    /// </summary>
    /// <param name="ACard">옮길 카드.</param>
    /// <param name="AToColumn">옮겨 갈 열.</param>
    /// <param name="AToLane">옮겨 갈 레인 키. 레인을 쓰지 않으면 빈 문자열.</param>
    /// <param name="AIndex">그 칸 안에서의 자리(0 부터). -1 이면 끝.</param>
    /// <returns>실제로 옮겼으면 True. <see cref="OnCardMoving"/> 이 막았으면 False.</returns>
    /// <remarks>주의: <b>코드로 옮겨도 <c>OnCardMoving</c>·<c>OnCardMoved</c> 가 발생한다</b> —
    ///   규칙 검사가 사용자 조작에서만 돌면 코드 경로로 규칙을 우회하게 된다.</remarks>
    function  MoveCard(ACard: TKanbanCard; AToColumn: TKanbanColumn;
      const AToLane: string = ''; AIndex: Integer = -1): Boolean;

    { IPrintable — 열을 가로로 나눠 찍는다. }
    /// <summary>
    ///   주어진 지면에 맞춰 인쇄 배치를 계산하고 총 페이지 수를 돌려줍니다(<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">지면 정보.</param>
    /// <returns>총 페이지 수. 열이 없으면 0.</returns>
    /// <remarks>주의: 보드는 <b>가로로만</b> 나눕니다. 세로로도 자르면 한 카드가 두 장에 걸쳐
    ///   반씩 나오는데, 목록과 달리 카드는 반쪽이 읽히지 않습니다.</remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>계산된 배치로 한 페이지를 캔버스에 그립니다(<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">그릴 캔버스.</param>
    /// <param name="APage">그릴 페이지 정보.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    /// <summary>지금 고른 카드(없으면 nil).</summary>
    property SelectedCard: TKanbanCard read FSelected;
  published
    /// <summary>Delete 키로 고른 카드를 지울 수 있는지. 기본 True.</summary>
    /// <remarks>지우기 전에 <see cref="OnCardDeleting"/> 으로 묻는다 — 되돌릴 수 없는 동작이라
    ///   확인이 필요하면 앱이 그 자리에서 물어보면 된다.</remarks>
    property AllowCardDelete: Boolean read FAllowCardDelete write FAllowCardDelete default True;
    /// <summary>F2·더블클릭으로 카드 제목을 그 자리에서 고칠 수 있는지. 기본 True.</summary>
    property AllowCardEdit: Boolean read FAllowCardEdit write FAllowCardEdit default True;
    /// <summary>카드를 끌어 옮길 수 있는지. 기본 True.</summary>
    property AllowDrag: Boolean read FAllowDrag write SetAllowDrag default True;
    /// <summary>
    ///   카드 오른쪽 위에 그릴 단추. 기본은 <b>고치기(…)와 지우기(×) 둘 다</b>.
    /// </summary>
    /// <remarks>단추를 눌러도 <b>다른 경로와 같은 길</b>을 지난다 —
    ///   ×는 <see cref="OnDeleteRequest"/> → <see cref="AllowCardDelete"/> →
    ///   <see cref="OnCardDeleting"/>, …는 <see cref="OnEditRequest"/> →
    ///   <see cref="AllowCardEdit"/>. 새 경로를 만들면 규칙이 두 벌이 된다.</remarks>
    property CardButtons: TKanbanCardButtons read FCardButtons write SetCardButtons
      default [kcbEdit, kcbDelete];
    /// <summary>
    ///   카드 단추를 언제 그릴지. 기본 <c>kbsHover</c>.
    /// </summary>
    /// <remarks>
    ///   주의: 기본을 <c>kbsAll</c> 로 두지 않은 이유 — 카드가 빽빽한 보드에서 <b>항상 보이는 ×는
    ///   오폭을 부른다</b>. 지우기는 되돌릴 수 없으므로 그 카드로 손이 간 순간에만 나타나는 편이
    ///   안전하다(페이지컨트롤 탭의 닫기 단추와 같은 규칙이다).
    /// </remarks>
    property CardButtonStyle: TKanbanCardButtonStyle read FCardButtonStyle
      write SetCardButtonStyle default kbsHover;
    /// <summary>카드 사이 간격(96DPI 논리값). 기본 6.</summary>
    property CardGap: Integer read FCardGap write SetCardGap default 6;
    /// <summary>
    ///   카드의 모양 — 테두리·모서리·그림자·여백.
    /// </summary>
    /// <remarks>카드별로 <b>색</b>만 다르게 하려면 <see cref="TKanbanCard.Color"/> 를 쓴다.
    ///   여기서 안 되는 모양은 <see cref="OnDrawCard"/> 로 직접 그린다.</remarks>
    property CardStyle: TKanbanCardStyle read FCardStyle write SetCardStyle;
    /// <summary>카드 높이(96DPI 논리값). 기본 56.</summary>
    /// <remarks>주의: 높이는 <b>고정</b>이다. HTML 이 길면 카드 안에서 잘린다 — 내용에 따라
    ///   높이를 달리하면 자리 계산(슬롯)이 통째로 달라지므로 별도 작업으로 둔다.</remarks>
    property CardHeight: Integer read FCardHeight write SetCardHeight default 56;
    /// <summary>
    ///   모든 카드에 공통으로 쓰는 HTML 틀. 카드마다 <c>{caption}</c>·<c>{text}</c>·
    ///   <c>{lane}</c>·<c>{key}</c> 가 그 카드의 값으로 바뀐다.
    /// </summary>
    /// <remarks>
    ///   <code>
    ///   Kanban.CardTemplate :=
    ///     '&lt;b&gt;{caption}&lt;/b&gt;&lt;br&gt;&lt;span style="color:#64748b"&gt;{text}&lt;/span&gt;';
    ///   </code>
    ///   주의: 카드마다 <b>구조</b>가 다르면 틀 하나로는 안 된다 — 그때는
    ///   <see cref="TKanbanCard.Html"/> 을 카드별로 주거나 <see cref="OnGetCardHtml"/> 을 쓴다.
    ///   주의: 치환은 단순 문자열 바꾸기다. 값에 <c>&lt;</c> 가 들어 있으면 태그로 읽히므로
    ///   위험한 값은 앱이 미리 이스케이프한다.
    /// </remarks>
    property CardTemplate: string read FCardTemplate write SetCardTemplate;
    /// <summary>열 사이 간격(96DPI 논리값). 기본 8.</summary>
    property ColumnGap: Integer read FColumnGap write SetColumnGap default 8;
    /// <summary>열 목록.</summary>
    property Columns: TKanbanColumns read FColumns write SetColumns stored IsColumnsStored;
    /// <summary>열 하나의 폭(96DPI 논리값). 기본 200.</summary>
    property ColumnWidth: Integer read FColumnWidth write SetColumnWidth default 200;
    /// <summary>열 머리글 높이(96DPI 논리값). 기본 30.</summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 30;
    /// <summary>레인 머리글 폭(96DPI 논리값). 기본 84. 레인이 없으면 쓰이지 않는다.</summary>
    property LaneHeaderWidth: Integer read FLaneHeaderWidth write SetLaneHeaderWidth default 84;
    /// <summary>가로 그룹(스윔레인) 목록. 비우면 평범한 보드가 된다.</summary>
    property Lanes: TKanbanLanes read FLanes write SetLanes stored IsLanesStored;
    /// <summary>열 머리글 오른쪽에 카드 추가(+) 단추를 그릴지. 기본 True.</summary>
    /// <remarks>누르면 빈 제목의 카드를 만들고 <b>곧바로 인라인 편집</b>을 띄운다 —
    ///   제목 없는 카드가 남지 않도록 Esc 로 취소하면 그 카드는 지워진다.</remarks>
    property ShowAddButton: Boolean read FShowAddButton write SetShowAddButton default True;
    /// <summary>열 머리글에 카드 수(와 WIP 한계)를 적을지. 기본 True.</summary>
    property ShowCardCount: Boolean read FShowCardCount write SetShowCardCount default True;

    /// <summary>
    ///   [+] 를 눌렀을 때 — <c>AHandled := True</c> 면 <b>내장 추가·인라인 편집을 건너뛴다</b>.
    /// </summary>
    /// <remarks>앱이 자기 대화상자로 새 일감을 받고 싶을 때 쓴다. 만든 카드를 보드에 넣는 것은
    ///   <see cref="AddCard"/> 또는 <c>Columns[i].Cards.Add</c> 로 하면 된다.</remarks>
    property OnAddRequest: TKanbanAddRequestEvent read FOnAddRequest write FOnAddRequest;
    /// <summary>
    ///   Delete 키를 눌렀을 때 — <c>AHandled := True</c> 면 <b>내장 삭제를 건너뛴다</b>.
    /// </summary>
    /// <remarks>확인 대화상자를 띄우고 앱이 <see cref="DeleteCard"/> 를 부르는 자리다.
    ///   단순히 못 지우게 할 거면 <see cref="OnCardDeleting"/> 에서 막는 편이 낫다.</remarks>
    property OnDeleteRequest: TKanbanRequestEvent read FOnDeleteRequest write FOnDeleteRequest;
    /// <summary>
    ///   F2·더블클릭으로 편집을 시작하려 할 때 — <c>AHandled := True</c> 면
    ///   <b>내장 인라인 편집을 건너뛴다</b>.
    /// </summary>
    /// <remarks>주의: 제목만 고치는 인라인 편집으로는 모자라고 본문·기한·담당자까지 받아야 할 때,
    ///   여기서 앱의 상세 편집 대화상자를 연다.</remarks>
    property OnEditRequest: TKanbanRequestEvent read FOnEditRequest write FOnEditRequest;
    /// <summary>
    ///   카드가 만들어진 뒤 — 값까지 다 채워진 상태로 온다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>이 알림은 <see cref="AddCard"/>·[+] 경로에서만 온다.</b>
    ///   <c>Columns[i].Cards.Add(...)</c> 로 앱이 직접 넣은 것은 알리지 않는다 — 컬렉션이
    ///   카드를 끼우는 시점에는 <b>제목이 아직 비어 있어</b> 알려도 쓸모가 없고, 앱이 스스로
    ///   넣은 것이라 이미 알고 있기 때문이다.
    ///   반대쪽인 <see cref="OnCardRemoved"/> 는 <b>모든 경로</b>에서 온다(비대칭이 의도적이다 —
    ///   지우기는 컨트롤의 Delete 키로도 일어난다).
    /// </remarks>
    property OnCardAdded: TKanbanCardEvent read FOnCardAdded write FOnCardAdded;
    /// <summary>
    ///   카드가 보드에서 <b>빠지기 직전</b> — 아직 살아 있어 <c>Key</c>·<c>Caption</c> 을 읽을 수 있다.
    /// </summary>
    /// <remarks>
    ///   <para>주의: <b>어느 경로로 지워도 온다</b> — Delete 키·<see cref="DeleteCard"/>·
    ///   <c>Card.Free</c>·<c>Cards.Clear</c>·<c>Columns.Delete</c> 전부. 컬렉션이 항목을
    ///   빼내는 순간을 잡기 때문이다.</para>
    ///   <para>주의: <b>여기서 카드를 보관하지 말 것</b> — 돌아가면 곧 해제된다. 필요한 값
    ///   (<c>Key</c> 등)만 복사해 둔다.</para>
    ///   <para>주의: 보드가 해제되는 중에는 오지 않는다 — 창을 닫으며 카드가 전부 빠지는 것을
    ///   "사용자가 지웠다"로 읽으면 서버에 삭제가 쏟아진다.</para>
    /// </remarks>
    property OnCardRemoved: TKanbanCardEvent read FOnCardRemoved write FOnCardRemoved;
    /// <summary>카드를 만들기 직전 — <c>AAllow := False</c> 로 막을 수 있다.</summary>
    property OnCardAdding: TKanbanCardAllowEvent read FOnCardAdding write FOnCardAdding;
    /// <summary>카드를 눌렀을 때.</summary>
    property OnCardClick: TKanbanCardEvent read FOnCardClick write FOnCardClick;
    /// <summary>카드를 지우기 직전 — <c>AAllow := False</c> 로 막을 수 있다.</summary>
    property OnCardDeleting: TKanbanCardAllowEvent read FOnCardDeleting write FOnCardDeleting;
    /// <summary>카드 제목을 고쳐 쓴 뒤.</summary>
    property OnCardEdited: TKanbanCardEditedEvent read FOnCardEdited write FOnCardEdited;
    /// <summary>카드를 두 번 눌렀을 때(상세 편집을 여는 자리).</summary>
    property OnCardDblClick: TKanbanCardEvent read FOnCardDblClick write FOnCardDblClick;
    /// <summary>카드를 옮긴 뒤.</summary>
    property OnCardMoved: TKanbanCardMovedEvent read FOnCardMoved write FOnCardMoved;
    /// <summary>
    ///   카드를 옮기기 직전 — <c>AAllow := False</c> 로 막을 수 있다.
    /// </summary>
    /// <remarks>주의: 상태 전이 규칙·권한은 <b>여기 한 곳</b>에서 본다. 코드로 옮기는
    ///   <see cref="MoveCard"/> 도 이 훅을 지나므로 규칙이 한 벌로 유지된다.</remarks>
    property OnCardMoving: TKanbanCardMovingEvent read FOnCardMoving write FOnCardMoving;
    /// <summary>카드를 직접 그릴 때(OwnerDraw). <c>AHandled := True</c> 면 기본 그리기를 건너뛴다.</summary>
    property OnDrawCard: TKanbanDrawCardEvent read FOnDrawCard write FOnDrawCard;
    /// <summary>
    ///   카드에 그릴 HTML 을 그때그때 만들어 줄 때. 여기서 준 값이 <b>가장 우선</b>한다.
    /// </summary>
    /// <remarks>카드마다 구조가 다른 경우(담당자 아바타가 있는 카드/없는 카드)에 쓴다.
    ///   그리는 중에 불리므로 <b>무거운 계산은 넣지 말 것</b>.</remarks>
    property OnGetCardHtml: TKanbanGetHtmlEvent read FOnGetCardHtml write FOnGetCardHtml;
    /// <summary>
    ///   열 본문 배경을 직접 그릴 때. <c>AHandled := True</c> 면 기본 배경을 건너뛴다.
    /// </summary>
    /// <remarks>
    ///   단계별 색만 필요하면 <see cref="TKanbanColumn.Color"/> 하나로 충분하다 —
    ///   이 훅은 그라디언트·무늬·상태 표시처럼 <b>색 하나로 안 되는</b> 배경을 위한 것이다.
    /// </remarks>
    property OnDrawColumn: TKanbanDrawColumnEvent read FOnDrawColumn write FOnDrawColumn;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property Height;
    property TabOrder;
    property TabStop;
    property Visible;
    property Width;
  end;

/// <summary>람다를 <see cref="TKanbanGetHtmlEvent"/>(<c>OnGetCardHtml</c>) 로 바꾼다.</summary>
/// <param name="AOwner">람다를 쥔 어댑터의 주인 — 보통 칸반 자신. 주인이 해제될 때 람다도 풀린다.</param>
/// <param name="AProc">부를 람다.</param>
/// <returns>이벤트 프로퍼티에 대입할 메서드 포인터.</returns>
function MapEvent(AOwner: TComponent; const AProc: TKanbanGetHtmlProc): TKanbanGetHtmlEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,   { TList<TUIAElement> — UIA 요소를 모을 때만 쓴다 }
  Vcl.Animate,       { TAnimate.Run/Stop — 전역 엔진이 굴린다(컨트롤마다 타이머를 두지 않는다) }
  Vcl.Themes,
  Vcl.ControlEvents,
  Vcl.Style;
{$ENDREGION}

type
  { 람다 하나를 쥐고 TKanbanGetHtmlEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TKanbanGetHtmlAdapter = class(TComponent)
  public
    Proc: TKanbanGetHtmlProc;
    procedure Invoke(ASender: TObject; ACard: TKanbanCard; var AHtml: string);
  end;

procedure TKanbanGetHtmlAdapter.Invoke(ASender: TObject; ACard: TKanbanCard; var AHtml: string);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, ACard, AHtml);
end;

function MapEvent(AOwner: TComponent; const AProc: TKanbanGetHtmlProc): TKanbanGetHtmlEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TKanbanGetHtmlAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

const
  { 96DPI 기준 논리값 — 쓸 때 MulDiv 로 올린다. }
  KB_PAD_96 = 6;
  KB_LANE_HEAD_96 = 22;   { 레인 머리글 띠 높이(레인이 있을 때) }
  KB_COLLAPSED_W_96 = 26; { 접힌 열의 폭 }
  KB_DRAG_THRESHOLD = 4;  { 이만큼 움직여야 드래그로 본다 }
  KB_MIN_LANE_ROWS = 1;   { 레인이 비어도 이만큼 높이는 남긴다 }

  { UIA 요소 Id 의 자릿수 — 열·레인·카드 세 계층이 한 번호 공간을 나눠 쓴다.
    주의: 목록 인덱스를 그대로 Id 로 쓰는 다른 컨트롤(TToolBar·TNavView)과 다른 이유는
    칸반의 요소가 <b>2차원 격자 안의 목록</b>이라 인덱스 하나로는 자리를 못 가리키기 때문이다.
    상한: 열 2147 · 레인 99 · 셀당 카드 9999. }
  KB_UIA_COL = 1000000;
  KB_UIA_LANE = 10000;

{$REGION 'TKanbanMoveInfo'}

function TKanbanMoveInfo.IsReorder: Boolean;
begin
  Result := (FromColumn = ToColumn) and SameText(FromLane, ToLane);
end;

{$ENDREGION}

{$REGION 'TKanbanCardStyle'}

function TKanbanCardStyle.IsShadowAlphaStored: Boolean;
begin
  Result := Abs(FShadowAlpha - 0.16) > 1E-6;
end;

function TKanbanCardStyle.IsSelectedBorderWidthStored: Boolean;
begin
  Result := Abs(FSelectedBorderWidth - 1) > 1E-6;
end;

function TKanbanCardStyle.IsBorderWidthStored: Boolean;
begin
  Result := Abs(FBorderWidth - 1) > 1E-6;
end;

constructor TKanbanCardStyle.Create(AOwner: TPersistent = nil);
begin
  inherited Create(AOwner);

  FBorderColor := clNone;
  FBorderWidth := 1.0;
  FPadding := 6;
  FRadius := 4;
  FSelectedBorderColor := clNone;
  FSelectedBorderWidth := 1.0;
  FShadow := True;
  FShadowAlpha := 0.16;
  FShadowColor := clNone;
  FShadowOffsetX := 2;
  FShadowOffsetY := 3;
end;

procedure TKanbanCardStyle.Assign(ASource: TPersistent);
begin
  if ASource is TKanbanCardStyle then
  begin
    var LSrc := TKanbanCardStyle(ASource);

    FBorderColor := LSrc.FBorderColor;
    FBorderWidth := LSrc.FBorderWidth;
    FPadding := LSrc.FPadding;
    FRadius := LSrc.FRadius;
    FSelectedBorderColor := LSrc.FSelectedBorderColor;
    FSelectedBorderWidth := LSrc.FSelectedBorderWidth;
    FShadow := LSrc.FShadow;
    FShadowAlpha := LSrc.FShadowAlpha;
    FShadowColor := LSrc.FShadowColor;
    FShadowOffsetX := LSrc.FShadowOffsetX;
    FShadowOffsetY := LSrc.FShadowOffsetY;

    Change(pcRelayout);

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TKanbanCardStyle.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetBorderWidth(AValue: Single);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FBorderWidth <> AValue then
  begin
    FBorderWidth := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetPadding(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FPadding <> AValue then
  begin
    FPadding := AValue;
    Change(pcRelayout);
  end;
end;

procedure TKanbanCardStyle.SetRadius(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRadius <> AValue then
  begin
    FRadius := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetSelectedBorderColor(AValue: TColor);
begin
  if FSelectedBorderColor <> AValue then
  begin
    FSelectedBorderColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetSelectedBorderWidth(AValue: Single);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FSelectedBorderWidth <> AValue then
  begin
    FSelectedBorderWidth := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetShadow(AValue: Boolean);
begin
  if FShadow <> AValue then
  begin
    FShadow := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetShadowAlpha(AValue: Single);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue > 1 then
  begin
    AValue := 1;
  end;

  if FShadowAlpha <> AValue then
  begin
    FShadowAlpha := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetShadowColor(AValue: TColor);
begin
  if FShadowColor <> AValue then
  begin
    FShadowColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetShadowOffsetX(AValue: Integer);
begin
  if FShadowOffsetX <> AValue then
  begin
    FShadowOffsetX := AValue;
    Change(pcRepaint);
  end;
end;

procedure TKanbanCardStyle.SetShadowOffsetY(AValue: Integer);
begin
  if FShadowOffsetY <> AValue then
  begin
    FShadowOffsetY := AValue;
    Change(pcRepaint);
  end;
end;

{$ENDREGION}

{$REGION 'TKanbanCard'}

constructor TKanbanCard.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clNone;
end;

function TKanbanCard.Column: TKanbanColumn;
begin
  Result := nil;

  if not (Collection is TKanbanCards) then
  begin
    Exit;
  end;

  var LOwner := TKanbanCards(Collection).Owner;
  if LOwner is TKanbanColumn then
  begin
    Result := TKanbanColumn(LOwner);
  end;
end;

function TKanbanCard.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
    Exit;
  end;

  Result := inherited GetDisplayName;
end;

procedure TKanbanCard.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TKanbanCard.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TKanbanCard.SetHtml(const AValue: string);
begin
  if FHtml <> AValue then
  begin
    FHtml := AValue;
    Changed(False);
  end;
end;

procedure TKanbanCard.SetLane(const AValue: string);
begin
  if FLane <> AValue then
  begin
    FLane := AValue;
    Changed(True);          { 레인이 바뀌면 배치가 통째로 달라진다 }
  end;
end;

procedure TKanbanCard.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TKanbanCards'}

constructor TKanbanCards.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TKanbanCard);
end;

function TKanbanCards.Add(const ACaption: string; const AText: string = '';
  const ALane: string = ''): TKanbanCard;
begin
  Result := TKanbanCard(inherited Add);
  Result.Caption := ACaption;
  Result.Text := AText;
  Result.Lane := ALane;
end;

function TKanbanCards.Board: TKanban;
begin
  Result := nil;

  { 카드 → 열 → 열 컬렉션 → 보드. 같은 유닛이라 protected GetOwner 를 부를 수 있다. }
  var LOwner := GetOwner;
  if not (LOwner is TKanbanColumn) then
  begin
    Exit;
  end;

  var LColl := TKanbanColumn(LOwner).Collection;
  if LColl is TKanbanColumns then
  begin
    Result := TKanbanColumns(LColl).Board;
  end;
end;

procedure TKanbanCards.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 빼내기 전에 알린다 — 뺀 뒤에는 이미 해제돼 값을 읽을 수 없다.
    지울 때는 통지가 둘(cnDeleting, cnExtracting) 온다. 둘 다 받으면 「지워졌다」가 카드마다 두 번 나간다 —
    컬렉션에서 빠지는 것은 어느 길이든 cnExtracting 을 지나므로 그것만 받는다. }
  if AAction = cnExtracting then
  begin
    var LBoard := Board;
    if Assigned(LBoard) and (AItem is TKanbanCard) then
    begin
      LBoard.CardRemoving(TKanbanCard(AItem));
    end;
  end;

  inherited Notify(AItem, AAction);
end;

procedure TKanbanCards.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LBoard := Board;
  if Assigned(LBoard) then
  begin
    LBoard.BoardChanged;
  end;
end;

function TKanbanCards.GetItem(AIndex: Integer): TKanbanCard;
begin
  Result := TKanbanCard(inherited GetItem(AIndex));
end;

procedure TKanbanCards.SetItem(AIndex: Integer; AValue: TKanbanCard);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TKanbanColumn'}

constructor TKanbanColumn.Create(ACollection: TCollection);
begin
  FColor := clNone;

  { 주의: <b>하위 컬렉션은 <c>inherited</c> 보다 먼저 만든다.</b> <c>inherited Create</c> 안에서
    이 항목이 컬렉션에 끼워지고, 그 순간 <see cref="TKanbanColumns.Update"/> → 보드의
    <c>Layout</c> 이 <b>곧바로</b> 돈다. 그때 <c>FCards</c> 가 nil 이면 <c>Cards.Count</c> 에서
    접근 위반이다 — 컴파일은 통과하고 <b>보드를 처음 여는 순간</b> 죽는다. }
  FCards := TKanbanCards.Create(Self);

  inherited Create(ACollection);
end;

destructor TKanbanColumn.Destroy;
begin
  FCards.Free;

  inherited Destroy;
end;

function TKanbanColumn.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
    Exit;
  end;

  Result := inherited GetDisplayName;
end;

function TKanbanColumn.IsOverWip: Boolean;
begin
  Result := (FWipLimit > 0) and (FCards.Count > FWipLimit);
end;

procedure TKanbanColumn.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TKanbanColumn.SetCards(AValue: TKanbanCards);
begin
  FCards.Assign(AValue);
end;

procedure TKanbanColumn.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed <> AValue then
  begin
    FCollapsed := AValue;
    Changed(True);
  end;
end;

procedure TKanbanColumn.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TKanbanColumn.SetWipLimit(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FWipLimit <> AValue then
  begin
    FWipLimit := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TKanbanColumns'}

constructor TKanbanColumns.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TKanbanColumn);
end;

function TKanbanColumns.Add(const ACaption: string; const AKey: string = '';
  AWipLimit: Integer = 0): TKanbanColumn;
begin
  Result := TKanbanColumn(inherited Add);
  Result.Caption := ACaption;
  Result.WipLimit := AWipLimit;

  if AKey <> '' then
  begin
    Result.Key := AKey;
  end
  else
  begin
    Result.Key := ACaption;
  end;
end;

function TKanbanColumns.Board: TKanban;
begin
  Result := nil;

  var LOwner := GetOwner;
  if LOwner is TKanban then
  begin
    Result := TKanban(LOwner);
  end;
end;

procedure TKanbanColumns.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LBoard := Board;
  if Assigned(LBoard) then
  begin
    LBoard.BoardChanged;
  end;
end;

function TKanbanColumns.FindByKey(const AKey: string): TKanbanColumn;
begin
  Result := nil;

  for var I := 0 to Count - 1 do
  begin
    if SameText(GetItem(I).Key, AKey) then
    begin
      Result := GetItem(I);
      Exit;
    end;
  end;
end;

function TKanbanColumns.GetItem(AIndex: Integer): TKanbanColumn;
begin
  Result := TKanbanColumn(inherited GetItem(AIndex));
end;

procedure TKanbanColumns.SetItem(AIndex: Integer; AValue: TKanbanColumn);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TKanbanLane'}

constructor TKanbanLane.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clNone;
end;

function TKanbanLane.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
    Exit;
  end;

  Result := inherited GetDisplayName;
end;

procedure TKanbanLane.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TKanbanLane.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TKanbanLanes'}

constructor TKanbanLanes.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TKanbanLane);
end;

function TKanbanLanes.Add(const ACaption: string; const AKey: string = ''): TKanbanLane;
begin
  Result := TKanbanLane(inherited Add);
  Result.Caption := ACaption;

  if AKey <> '' then
  begin
    Result.Key := AKey;
  end
  else
  begin
    Result.Key := ACaption;
  end;
end;

function TKanbanLanes.Board: TKanban;
begin
  Result := nil;

  var LOwner := GetOwner;
  if LOwner is TKanban then
  begin
    Result := TKanban(LOwner);
  end;
end;

procedure TKanbanLanes.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LBoard := Board;
  if Assigned(LBoard) then
  begin
    LBoard.BoardChanged;
  end;
end;

function TKanbanLanes.GetItem(AIndex: Integer): TKanbanLane;
begin
  Result := TKanbanLane(inherited GetItem(AIndex));
end;

function TKanbanLanes.IndexOfKey(const AKey: string): Integer;
begin
  Result := -1;

  for var I := 0 to Count - 1 do
  begin
    if SameText(GetItem(I).Key, AKey) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

procedure TKanbanLanes.SetItem(AIndex: Integer; AValue: TKanbanLane);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TKanban'}

function TKanban.IsLanesStored: Boolean;
begin
  Result := Lanes.Count > 0;
end;

function TKanban.IsColumnsStored: Boolean;
begin
  Result := Columns.Count > 0;
end;

constructor TKanban.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FColumns := TKanbanColumns.Create(Self);
  FLanes := TKanbanLanes.Create(Self);

  FCardStyle := TKanbanCardStyle.Create(Self);
  FCardStyle.OnChanged := StyleChanged;

  { 주의: 탭 순서에 넣는다(베이스 기본은 False). 그러지 않으면 <b>마우스로 눌러야만</b> 포커스를
    받아, 키보드만 쓰는 사용자는 보드에 <b>진입조차 할 수 없다</b>. 보드 전체가 탭 스톱 하나이고 카드 사이는 화살표로 옮긴다. }
  TabStop := True;

  FAllowCardDelete := True;
  FAllowCardEdit := True;
  FCardButtons := [kcbEdit, kcbDelete];
  FCardButtonStyle := kbsHover;
  FAllowDrag := True;
  FShowAddButton := True;
  FCardGap := 6;
  FCardHeight := 56;
  FColumnGap := 8;
  FColumnWidth := 200;
  FHeaderHeight := 30;
  FLaneHeaderWidth := 84;
  FShowCardCount := True;

  FDropColumn := -1;
  FDropIndex := -1;
  FDropLane := -1;
  FDragScale := 1.0;

  Width := 600;
  Height := 360;
end;

destructor TKanban.Destroy;
begin
  { 주의: 남은 애니메이션을 먼저 끊는다 — 콜백이 해제된 보드를 만지면 AV 다. }
  TAnimate.Stop(Self);

  FEditCard := nil;

  FCardStyle.Free;
  FLanes.Free;
  FColumns.Free;

  inherited Destroy;
end;

function TKanban.AddButtonAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not FShowAddButton then
  begin
    Exit;
  end;

  for var I := 0 to FColumns.Count - 1 do
  begin
    var LRect := AddButtonRect(I);
    if not LRect.IsEmpty and PtInRect(LRect, Point(AX, AY)) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TKanban.AddButtonRect(AColumnIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if not FShowAddButton or (AColumnIndex < 0) or (AColumnIndex >= FColumns.Count) then
  begin
    Exit;
  end;

  if FColumns[AColumnIndex].Collapsed then
  begin
    Exit;                               { 접힌 열에는 자리가 없다 }
  end;

  var LHeadH := MulDiv(FHeaderHeight, CurrentPPI, 96);
  var LPad := MulDiv(KB_PAD_96, CurrentPPI, 96);
  var LSize := LHeadH - LPad * 2;

  var LRight := ColumnLeft(AColumnIndex) + ColumnWidthOf(AColumnIndex) - ScrollLeft - LPad;

  Result := Rect(LRight - LSize, LPad, LRight, LPad + LSize);
end;

function TKanban.CardButtonAt(AX, AY: Integer; ACard: TKanbanCard;
  out AButton: TKanbanCardButton): Boolean;
begin
  Result := False;
  AButton := kcbDelete;

  if not ShouldShowButtons(ACard) then
  begin
    Exit;
  end;

  var LCol := 0;
  var LLane := 0;
  var LSlot := 0;
  if not SlotOfCard(ACard, LCol, LLane, LSlot) then
  begin
    Exit;
  end;

  var LRect := CardClientRect(LCol, LLane, LSlot);

  for var LBtn := Low(TKanbanCardButton) to High(TKanbanCardButton) do
  begin
    if not (LBtn in FCardButtons) then
    begin
      Continue;
    end;

    if PtInRect(CardButtonRect(LRect, LBtn), Point(AX, AY)) then
    begin
      AButton := LBtn;
      Result := True;

      Exit;
    end;
  end;
end;

function TKanban.CardButtonRect(const ACardRect: TRect;
  AButton: TKanbanCardButton): TRect;
begin
  { 페이지컨트롤 탭과 같은 크기 규칙. 오른쪽부터 ×, 그 왼쪽에 … 순으로 놓는다 —
    지우기가 가장 바깥이라 손이 먼저 닿지만, 호버해야 나타나므로 오폭 위험은 낮다. }
  var LSize := MulDiv(14, CurrentPPI, 96);
  var LMargin := MulDiv(4, CurrentPPI, 96);

  var LRight := ACardRect.Right - LMargin;
  if (AButton = kcbEdit) and (kcbDelete in FCardButtons) then
  begin
    Dec(LRight, LSize + MulDiv(2, CurrentPPI, 96));
  end;

  Result := Rect(LRight - LSize, ACardRect.Top + LMargin, LRight,
    ACardRect.Top + LMargin + LSize);
end;

procedure TKanban.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  { 창 밖으로 나가면 호버 표시를 지운다 — 안 지우면 단추가 남아 "여기 있다"고 거짓말한다. }
  if Assigned(FHoverCard) or FHoverOnButton then
  begin
    FHoverCard := nil;
    FHoverOnButton := False;
    Invalidate;
  end;
end;

function TKanban.ShouldShowButtons(ACard: TKanbanCard): Boolean;
begin
  Result := False;

  if not Assigned(ACard) or (FCardButtons = []) then
  begin
    Exit;
  end;

  case FCardButtonStyle of
    kbsAll:      Result := True;
    kbsHover:    Result := ACard = FHoverCard;
    kbsSelected: Result := ACard = FSelected;
  end;
end;

procedure TKanban.UpdateHover(AX, AY: Integer);
begin
  var LCard := CardAt(AX, AY);

  { 주의: 호버 카드를 <b>먼저</b> 세운 뒤 단추 자리를 본다 — 단추는 호버 상태에서만 나타나므로,
    순서가 뒤바뀌면 처음 올려놓은 프레임에서는 단추를 눌러도 반응하지 않는다. }
  var LChanged := FHoverCard <> LCard;
  FHoverCard := LCard;

  var LBtn := kcbDelete;
  var LOnBtn := Assigned(LCard) and CardButtonAt(AX, AY, LCard, LBtn);

  if (FHoverOnButton <> LOnBtn) or (LOnBtn and (FHoverButton <> LBtn)) then
  begin
    LChanged := True;
  end;

  FHoverOnButton := LOnBtn;
  FHoverButton := LBtn;

  if LChanged then
  begin
    Invalidate;
  end;
end;

function TKanban.AddCard(AColumn: TKanbanColumn; const ACaption: string;
  const ALane: string = ''): TKanbanCard;
begin
  Result := nil;

  if not Assigned(AColumn) then
  begin
    Exit;
  end;

  var LCard := AColumn.Cards.Add(ACaption, '', ALane);

  var LAllow := True;
  if Assigned(FOnCardAdding) then
  begin
    FOnCardAdding(Self, LCard, LAllow);
  end;

  if not LAllow then
  begin
    { 막혔으면 그 자리에서 버린다 — 반쯤 만들어진 카드를 남기지 않는다. 더해진 적이 없으니 「지워졌다」도 알리지 않는다. }
    Inc(FSuppressCardRemoving);
    try
      LCard.Free;
    finally
      Dec(FSuppressCardRemoving);
    end;

    Exit;
  end;

  Layout;
  Invalidate;

  if Assigned(FOnCardAdded) then
  begin
    FOnCardAdded(Self, LCard);
  end;

  Result := LCard;
end;

procedure TKanban.BeginCardEdit(ACard: TKanbanCard);
begin
  if not Assigned(ACard) then
  begin
    Exit;
  end;

  { 주의: 가로채기를 <b>스위치보다 먼저</b> 본다 — <c>AllowCardEdit := False</c> 로 내장 편집만
    끄고 앱이 자기 대화상자를 여는 구성이 성립해야 하기 때문이다. }
  var LHandled := False;
  if Assigned(FOnEditRequest) then
  begin
    FOnEditRequest(Self, ACard, LHandled);
  end;

  if LHandled then
  begin
    Exit;
  end;

  if not FAllowCardEdit then
  begin
    Exit;
  end;

  var LCol := 0;
  var LLane := 0;
  var LSlot := 0;
  if not SlotOfCard(ACard, LCol, LLane, LSlot) then
  begin
    Exit;
  end;

  { 진행 중인 편집이 있으면 먼저 확정한다(두 개가 동시에 뜨지 않게). }
  EndCardEdit(True);

  if FCardEditor = nil then
  begin
    FCardEditor := TEdit.Create(Self);
    FCardEditor.Parent := Self;         // Parent 를 가장 먼저 — 핸들이 필요한 호출이 뒤따른다
    FCardEditor.Standalone := False;
    FCardEditor.ShowClearButton := False;
    FCardEditor.OnExit := CardEditorExit;
    FCardEditor.OnKeyDown := CardEditorKeyDown;
  end;

  var LRect := CardClientRect(LCol, LLane, LSlot);
  var LPad := MulDiv(KB_PAD_96, CurrentPPI, 96);
  var LLineH := MulDiv(20, CurrentPPI, 96);

  FEditCard := ACard;
  FCardEditor.Text := ACard.Caption;
  FCardEditor.SetBounds(LRect.Left + LPad, LRect.Top + LPad,
    Max(40, LRect.Width - LPad * 2), LLineH);
  FCardEditor.Visible := True;
  FCardEditor.SetFocus;
  FCardEditor.SelectAll;
end;

function TKanban.BoardLeft: Integer;
begin
  if FLanes.Count = 0 then
  begin
    Result := 0;
    Exit;
  end;

  Result := MulDiv(FLaneHeaderWidth, CurrentPPI, 96);
end;

function TKanban.CardAt(AX, AY: Integer): TKanbanCard;
begin
  Result := nil;

  var LCol := 0;
  var LLane := 0;
  var LSlot := 0;
  HitTestCell(AX, AY, LCol, LLane, LSlot);

  if (LCol < 0) or (LSlot < 0) then
  begin
    Exit;
  end;

  var LCards := CardsInCell(FColumns[LCol], LLane);
  if LSlot <= High(LCards) then
  begin
    Result := LCards[LSlot];
  end;
end;

function TKanban.CardHtmlOf(ACard: TKanbanCard): string;
begin
  Result := '';

  { 앱이 만들어 주는 것이 가장 우선한다 — 카드마다 구조가 다를 수 있기 때문이다. }
  if Assigned(FOnGetCardHtml) then
  begin
    FOnGetCardHtml(Self, ACard, Result);

    if Result <> '' then
    begin
      Exit;
    end;
  end;

  if ACard.Html <> '' then
  begin
    Result := ACard.Html;
    Exit;
  end;

  if FCardTemplate = '' then
  begin
    Exit;
  end;

  Result := FCardTemplate;
  Result := StringReplace(Result, '{caption}', ACard.Caption, [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{text}', ACard.Text, [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{lane}', ACard.Lane, [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{key}', ACard.Key, [rfReplaceAll, rfIgnoreCase]);
end;

function TKanban.CardRectOf(AColumnIndex, ALane, ASlot: Integer): TRect;
begin
  var LGap := MulDiv(FCardGap, CurrentPPI, 96);
  var LH := MulDiv(FCardHeight, CurrentPPI, 96);
  var LPad := MulDiv(KB_PAD_96, CurrentPPI, 96);

  var LLeft := ColumnLeft(AColumnIndex) + LPad;
  var LRight := LLeft + ColumnWidthOf(AColumnIndex) - LPad * 2;

  var LTop := FLaneTop[ALane] + LPad + ASlot * (LH + LGap);
  if FLanes.Count > 0 then
  begin
    Inc(LTop, MulDiv(KB_LANE_HEAD_96, CurrentPPI, 96));
  end;

  Result := Rect(LLeft, LTop, LRight, LTop + LH);
end;

function TKanban.CardClientRect(AColumnIndex, ALane, ASlot: Integer): TRect;
begin
  Result := ContentToClient(CardRectOf(AColumnIndex, ALane, ASlot));
end;

function TKanban.ClientToContent(AX, AY: Integer): TPoint;
begin
  var LOff := ContentOffset;

  Result := Point(AX - LOff.X, AY - LOff.Y);
end;

function TKanban.ContentOffset: TPoint;
begin
  { 내용 좌표에 이만큼 더하면 클라이언트 좌표가 된다. 세로는 열 머리글만큼 내려가고,
    가로·세로 모두 스크롤한 만큼 당겨진다. }
  Result := Point(-ScrollLeft, MulDiv(FHeaderHeight, CurrentPPI, 96) - ScrollTop);
end;

function TKanban.ContentToClient(const ARect: TRect): TRect;
begin
  var LOff := ContentOffset;

  Result := ARect;
  OffsetRect(Result, LOff.X, LOff.Y);
end;

function TKanban.CardsInCell(AColumn: TKanbanColumn; ALane: Integer): TArray<TKanbanCard>;
begin
  SetLength(Result, 0);

  if not Assigned(AColumn) then
  begin
    Exit;
  end;

  for var I := 0 to AColumn.Cards.Count - 1 do
  begin
    if LaneOfCard(AColumn.Cards[I]) = ALane then
    begin
      Result := Result + [AColumn.Cards[I]];
    end;
  end;
end;

function TKanban.FinishEdit: Boolean;
begin
  EndCardEdit(True);
  Result := inherited FinishEdit;
end;

procedure TKanban.CardEditorExit(ASender: TObject);
begin
  EndCardEdit(True);
end;

procedure TKanban.CardEditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
    begin
      AKey := 0;
      EndCardEdit(True);
    end;

    VK_ESCAPE:
    begin
      AKey := 0;
      EndCardEdit(False);
    end;
  end;
end;

procedure TKanban.Clear;
begin
  FSelected := nil;
  FDragCard := nil;
  FColumns.Clear;
  FLanes.Clear;

  Layout;
  Invalidate;
end;

procedure TKanban.CardRemoving(ACard: TKanbanCard);
begin
  { 주의: 보드가 해제되는 중이면 알리지 않는다 — 창을 닫으며 카드가 전부 빠지는 것을 "사용자가
    지웠다"로 읽으면 앱이 서버에 삭제를 쏟아붓는다. }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: 카드를 다른 열로 옮기는 것도 컬렉션에서는 「빼내기」다. 그것을 지운 것으로 알리면 옮기자마자 선택이 풀리고,
    OnCardRemoved 에서 서버의 것을 지우는 앱은 <b>옮긴 카드를 지운다</b>. 받아들이지 않은 새 카드를 버릴 때도 같다. }
  if FSuppressCardRemoving > 0 then
  begin
    Exit;
  end;

  { 가리키고 있던 참조를 여기서 전부 끊는다 — DeleteCard 를 지나지 않는 경로
    (Card.Free·Cards.Clear)도 이 길로 오므로, 끊는 자리를 한 곳으로 모은다. }
  if FSelected = ACard then
  begin
    FSelected := nil;
  end;

  if FHoverCard = ACard then
  begin
    FHoverCard := nil;
    FHoverOnButton := False;
  end;

  if FDragCard = ACard then
  begin
    FDragCard := nil;
    FDragging := False;
  end;

  if FFlyCard = ACard then
  begin
    TAnimate.Stop(Self);
    FFlyActive := False;
    FFlyCard := nil;
  end;

  if FEditCard = ACard then
  begin
    FEditCard := nil;

    if Assigned(FCardEditor) then
    begin
      FCardEditor.Visible := False;
    end;
  end;

  if Assigned(FOnCardRemoved) then
  begin
    FOnCardRemoved(Self, ACard);
  end;
end;

procedure TKanban.BoardChanged;
begin
  { 주의: 해제 중에는 손대지 않는다 — 컬렉션이 비워지며 변경 알림이 한 번 더 온다. }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  Layout;
  Invalidate;
end;

function TKanban.DeleteCard(ACard: TKanbanCard): Boolean;
begin
  Result := False;

  if not Assigned(ACard) then
  begin
    Exit;
  end;

  var LAllow := True;
  if Assigned(FOnCardDeleting) then
  begin
    FOnCardDeleting(Self, ACard, LAllow);
  end;

  if not LAllow then
  begin
    Exit;
  end;

  { 주의: 가리키던 참조를 끊고 <see cref="OnCardRemoved"/> 를 알리는 일은
    <see cref="CardRemoving"/> 한 곳이 맡는다 — 여기서 또 끊으면 두 벌이 되어
    한쪽만 고쳐지는 날이 온다. }
  ACard.Free;                           { 컬렉션에서 빠지며 Notify → CardRemoving 이 돈다 }

  Result := True;
end;

procedure TKanban.EndCardEdit(AAccept: Boolean);
begin
  if not Assigned(FEditCard) then
  begin
    Exit;
  end;

  { 주의: 재진입 방지 — Visible := False 가 포커스를 옮기며 OnExit 가 다시 들어온다. }
  var LCard := FEditCard;
  FEditCard := nil;

  var LNew := '';
  if Assigned(FCardEditor) then
  begin
    LNew := FCardEditor.Text;
    FCardEditor.Visible := False;
  end;

  if AAccept then
  begin
    if LNew <> LCard.Caption then
    begin
      var LOld := LCard.Caption;
      LCard.Caption := LNew;

      if Assigned(FOnCardEdited) then
      begin
        FOnCardEdited(Self, LCard, LOld);
      end;
    end;
  end
  else
  begin
    { 제목 없이 만들어진 카드를 Esc 로 취소하면 그 카드는 남길 이유가 없다. }
    if LCard.Caption = '' then
    begin
      DeleteCard(LCard);
    end;
  end;

  Invalidate;

  if CanFocus then
  begin
    SetFocus;
  end;
end;

function TKanban.ColumnLeft(AIndex: Integer): Integer;
begin
  var LGap := MulDiv(FColumnGap, CurrentPPI, 96);

  Result := BoardLeft + LGap;
  for var I := 0 to AIndex - 1 do
  begin
    Inc(Result, ColumnWidthOf(I) + LGap);
  end;
end;

function TKanban.ColumnWidthOf(AIndex: Integer): Integer;
begin
  if (AIndex >= 0) and (AIndex < FColumns.Count) and FColumns[AIndex].Collapsed then
  begin
    Result := MulDiv(KB_COLLAPSED_W_96, CurrentPPI, 96);
    Exit;
  end;

  Result := MulDiv(FColumnWidth, CurrentPPI, 96);
end;

procedure TKanban.DrawCard(ACard: TKanbanCard; const ARect: TRect;
  AState: TKanbanCardStates; AAlpha: Single; AShadow: Boolean);
begin
  var LPad := MulDiv(FCardStyle.Padding, CurrentPPI, 96);
  var LRadius := MulDiv(FCardStyle.Radius, CurrentPPI, 96);

  var LHandled := False;
  if Assigned(FOnDrawCard) then
  begin
    FOnDrawCard(Self, D2D, ACard, ARect, AState, LHandled);
  end;

  if LHandled then
  begin
    Exit;
  end;

  { 떠 있는 카드에는 그림자를 깐다 — 종이 한 장이 들려 있다는 신호다. }
  if AShadow and FCardStyle.Shadow then
  begin
    var LShadowColor := FCardStyle.ShadowColor;
    if (LShadowColor = clNone) or (LShadowColor = clDefault) then
    begin
      LShadowColor := clBlack;
    end;

    var LShadow := ARect;
    OffsetRect(LShadow, MulDiv(FCardStyle.ShadowOffsetX, CurrentPPI, 96),
      MulDiv(FCardStyle.ShadowOffsetY, CurrentPPI, 96));
    D2D.FillRoundRect(LShadow, LRadius, LShadowColor, FCardStyle.ShadowAlpha);
  end;

  var LCardBg := ACard.Color;
  if (LCardBg = clNone) or (LCardBg = clDefault) then
  begin
    LCardBg := Theme('bg.card');
  end;

  D2D.FillRoundRect(ARect, LRadius, LCardBg, AAlpha);

  var LBorder := FCardStyle.BorderColor;
  if (LBorder = clNone) or (LBorder = clDefault) then
  begin
    LBorder := Theme('border.subtle');
  end;

  var LBorderW := FCardStyle.BorderWidth;

  if kcsSelected in AState then
  begin
    LBorder := FCardStyle.SelectedBorderColor;
    if (LBorder = clNone) or (LBorder = clDefault) then
    begin
      LBorder := Theme('accent');
    end;

    LBorderW := FCardStyle.SelectedBorderWidth;
  end;

  if LBorderW > 0 then
  begin
    D2D.DrawRoundRectOutline(ARect, LRadius, LBorder, AAlpha, LBorderW);
  end;

  var LInner := Rect(ARect.Left + LPad, ARect.Top + LPad, ARect.Right - LPad, ARect.Bottom - LPad);

  { ── HTML 이 있으면 그것으로 그린다 ──
    주의: 엔진은 앱이 <c>FBHtml</c> 을 링크할 때만 등록된다. 없으면 태그를 걷어낸 글자로 떨어뜨려
    <b>빈 카드가 되지 않게</b> 한다 — 컨트롤 패키지가 litehtml 에 의존하지 않게 하려는 것이다. }
  var LHtml := CardHtmlOf(ACard);
  if LHtml <> '' then
  begin
    var LRenderer := RichTextRenderer;
    if Assigned(LRenderer) then
    begin
      LRenderer.Draw(D2D, LHtml, LInner,
        RichTextStyle(Theme('text'), Font.Name, Round(Font.Size)));
      Exit;
    end;

    { 주의: 여기 오지 않는다 — Vcl.RichText 가 자기 초기화에서 경량 span 엔진을 <b>기본</b>으로
      등록하므로 RichTextRenderer 는 nil 이 아니다. 그래도 와야 한다면
      아래 Caption/Text 경로가 글자를 그린다.
      주의: 여기에 태그를 손으로 걷어내는 폴백을 두지 않는다 — HTML 파서를 또 하나 만드는 셈이다. }
  end;

  var LLineH := MulDiv(18, CurrentPPI, 96);

  D2D.DrawTextRect(Rect(LInner.Left, LInner.Top, LInner.Right, LInner.Top + LLineH),
    ACard.Caption, taLeftJustify, Theme('text'), AAlpha);

  if ACard.Text <> '' then
  begin
    D2D.DrawTextRect(Rect(LInner.Left, LInner.Top + LLineH, LInner.Right, LInner.Bottom),
      ACard.Text, taLeftJustify, Theme('text.secondary'), AAlpha);
  end;
end;

function TKanban.FindCard(const AKey: string): TKanbanCard;
begin
  Result := nil;

  if AKey = '' then
  begin
    Exit;
  end;

  for var C := 0 to FColumns.Count - 1 do
  begin
    var LCards := FColumns[C].Cards;
    for var I := 0 to LCards.Count - 1 do
    begin
      if SameText(LCards[I].Key, AKey) then
      begin
        Result := LCards[I];
        Exit;
      end;
    end;
  end;
end;

procedure TKanban.FlyTo(ACard: TKanbanCard; const AFrom, ATo: TRect);
begin
  FFlyCard := ACard;
  FFlyFrom := AFrom;
  FFlyTo := ATo;
  FFlyRect := AFrom;
  FFlyActive := True;

  { 주의: "동작 줄이기"가 켜져 있으면 엔진이 트랙을 만들지 않고 끝 상태를 그 자리에서 적용한다 —
    애니메이션만 사라지고 결과는 같다. 그래서 여기서 따로 분기하지 않는다. }
  TAnimate.Run(Self, 150, ekOutCubic,
    procedure(AEased: Single)
    begin
      FFlyRect := Rect(
        FFlyFrom.Left   + Round((FFlyTo.Left   - FFlyFrom.Left)   * AEased),
        FFlyFrom.Top    + Round((FFlyTo.Top    - FFlyFrom.Top)    * AEased),
        FFlyFrom.Right  + Round((FFlyTo.Right  - FFlyFrom.Right)  * AEased),
        FFlyFrom.Bottom + Round((FFlyTo.Bottom - FFlyFrom.Bottom) * AEased));
      Invalidate;
    end,
    procedure
    begin
      FFlyActive := False;
      FFlyCard := nil;
      Invalidate;
    end);
end;

function TKanban.SlotOfCard(ACard: TKanbanCard; out AColumnIndex, ALane,
  ASlot: Integer): Boolean;
begin
  Result := False;
  AColumnIndex := -1;
  ALane := 0;
  ASlot := -1;

  if not Assigned(ACard) then
  begin
    Exit;
  end;

  for var C := 0 to FColumns.Count - 1 do
  begin
    for var L := 0 to LaneCount - 1 do
    begin
      var LCards := CardsInCell(FColumns[C], L);
      for var I := 0 to High(LCards) do
      begin
        if LCards[I] = ACard then
        begin
          AColumnIndex := C;
          ALane := L;
          ASlot := I;
          Result := True;
          Exit;
        end;
      end;
    end;
  end;
end;

procedure TKanban.DblClick;
begin
  inherited DblClick;

  if not Assigned(FSelected) then
  begin
    Exit;
  end;

  { 주의: "<c>OnCardDblClick</c> 이 걸려 있으면 인라인 편집을 건너뛴다" 같은 <b>암묵</b>
    규칙을 두지 않는다 — 핸들러를 붙였다는 사실만으로 다른 기능이 조용히 사라지는 것은 나쁘다.
    알림(<c>OnCardDblClick</c>)과 가로채기(<c>OnEditRequest</c>)를 갈라 두고,
    건너뛸지는 <c>AHandled</c> 로 <b>앱이 분명히 말한다</b>. }
  if Assigned(FOnCardDblClick) then
  begin
    FOnCardDblClick(Self, FSelected);
  end;

  BeginCardEdit(FSelected);
end;

procedure TKanban.DoCardClick(ACard: TKanbanCard);
begin
  if Assigned(FOnCardClick) then
  begin
    FOnCardClick(Self, ACard);
  end;
end;

procedure TKanban.DoCardMoved(const AInfo: TKanbanMoveInfo);
begin
  if Assigned(FOnCardMoved) then
  begin
    FOnCardMoved(Self, AInfo);
  end;
end;

function TKanban.DoCardMoving(const AInfo: TKanbanMoveInfo): Boolean;
begin
  Result := True;

  if Assigned(FOnCardMoving) then
  begin
    FOnCardMoving(Self, AInfo, Result);
  end;
end;

procedure TKanban.HitTestCell(AX, AY: Integer; out AColumn, ALane, ASlot: Integer;
  AForDrop: Boolean = False);
begin
  AColumn := -1;
  ALane := 0;
  ASlot := -1;

  { 주의: 그리는 쪽과 <b>같은 변환</b>을 쓴다 — 머리글 높이 부호가 어긋나면
    카드 한 칸씩 밀려 잡힌다(맨 아래 카드는 아예 잡히지 않는다). }
  var LPt := ClientToContent(AX, AY);
  var LX := LPt.X;
  var LY := LPt.Y;

  { 어느 열인가 — 폭이 열마다 다를 수 있어(접힘) 순서대로 훑는다. }
  for var I := 0 to FColumns.Count - 1 do
  begin
    var LLeft := ColumnLeft(I);
    if (LX >= LLeft) and (LX < LLeft + ColumnWidthOf(I)) then
    begin
      AColumn := I;
      Break;
    end;
  end;

  if AColumn < 0 then
  begin
    Exit;
  end;

  { 어느 레인인가 — 밴드 <b>밖</b>이면 가장 가까운 레인에 붙인다.
    주의: 밖일 때 <c>ALane</c> 을 초기값 0 으로 두면 <b>마지막 레인 아래</b>에 놓은 카드가
    <b>첫 레인 맨 위</b>로 튄다. 삽입 막대는 손이 있는
    자리에 그려지는데 결과만 다른 곳으로 가므로, 사용자에게는 "미리보기가 거짓말을 한다"로
    보인다 — 맞히는 쪽과 그리는 쪽이 <b>같은 답</b>을 내야 한다. }
  if LY < FLaneTop[0] then
  begin
    ALane := 0;
  end
  else
  begin
    ALane := LaneCount - 1;             { 아래로 벗어나면 마지막 레인 }

    for var I := 0 to LaneCount - 1 do
    begin
      if (LY >= FLaneTop[I]) and (LY < FLaneTop[I] + FLaneHeight[I]) then
      begin
        ALane := I;
        Break;
      end;
    end;
  end;

  { 그 칸 안에서 몇 번째 자리인가 — 카드 수를 넘으면 '맨 끝'을 뜻한다. }
  var LGap := MulDiv(FCardGap, CurrentPPI, 96);
  var LH := MulDiv(FCardHeight, CurrentPPI, 96);
  var LPad := MulDiv(KB_PAD_96, CurrentPPI, 96);

  var LTop := FLaneTop[ALane] + LPad;
  if FLanes.Count > 0 then
  begin
    Inc(LTop, MulDiv(KB_LANE_HEAD_96, CurrentPPI, 96));
  end;

  if LY < LTop then
  begin
    ASlot := 0;
    Exit;
  end;

  { 주의: <b>카드의 가운데를 경계로</b> 자리를 정한다 — 카드 위쪽 절반이면 그 앞, 아래쪽
    절반이면 그 뒤다.
    주의: 그냥 나눗셈이면 "마지막 카드 <b>뒤</b>" 자리가 레인 띠 <b>밖</b>에 있다.
    띠 높이가 카드 수만큼이라 그 자리를 가리키려면 다음 레인으로 넘어가야 하고, 그래서
    <b>마지막 레인에서만</b> 맨 뒤로 옮길 수 있게 된다. 가운데를 경계로 삼으면 띠 안에서
    모든 자리에 닿는다. }
  var LStep := LH + LGap;
  var LRel := LY - LTop;              { 칸 안에서의 세로 위치 }
  var LIdx := LRel div LStep;         { 몇 번째 카드 자리인가 }
  var LIn := LRel - LIdx * LStep;     { 그 자리 안에서의 오프셋 }

  var LCount := Length(CardsInCell(FColumns[AColumn], ALane));

  if AForDrop then
  begin
    { 드롭 — 카드 <b>가운데</b>가 경계다. 위쪽 절반이면 그 앞, 아래쪽 절반이면 그 뒤.
      주의: 그래야 띠 안에서 "맨 뒤" 자리에도 닿는다. }
    ASlot := LIdx;
    if LIn >= LH div 2 then
    begin
      Inc(ASlot);
    end;

    if ASlot > LCount then
    begin
      ASlot := LCount;
    end;

    Exit;
  end;

  { 선택 — 카드 <b>몸통</b> 안이어야 한다. 카드 사이 간격을 누른 것은 아무것도 안 누른 것이다. }
  if LIn > LH then
  begin
    ASlot := -1;

    Exit;
  end;

  ASlot := LIdx;
  if ASlot >= LCount then
  begin
    ASlot := -1;                      { 마지막 카드 아래의 빈 자리 }
  end;
end;

function TKanban.LaneCount: Integer;
begin
  { 주의: 레인이 없으면 '레인 하나'로 취급한다 — 배치 코드를 두 벌로 나누지 않기 위함이다. }
  Result := FLanes.Count;
  if Result = 0 then
  begin
    Result := 1;
  end;
end;

function TKanban.LaneOfCard(ACard: TKanbanCard): Integer;
begin
  if FLanes.Count = 0 then
  begin
    Result := 0;
    Exit;
  end;

  Result := FLanes.IndexOfKey(ACard.Lane);

  { 주의: 어느 레인과도 맞지 않으면 첫 레인에 놓는다 — 카드가 화면에서 사라지는 것보다 낫다. }
  if Result < 0 then
  begin
    Result := 0;
  end;
end;

procedure TKanban.Layout;
begin
  var LCount := LaneCount;
  SetLength(FLaneTop, LCount);
  SetLength(FLaneHeight, LCount);

  var LGap := MulDiv(FCardGap, CurrentPPI, 96);
  var LH := MulDiv(FCardHeight, CurrentPPI, 96);
  var LPad := MulDiv(KB_PAD_96, CurrentPPI, 96);

  var LHeadH := 0;
  if FLanes.Count > 0 then
  begin
    LHeadH := MulDiv(KB_LANE_HEAD_96, CurrentPPI, 96);
  end;

  var LY := 0;
  for var I := 0 to LCount - 1 do
  begin
    { 레인 높이는 그 레인에서 가장 많은 열의 카드 수로 정해진다. }
    var LMax := KB_MIN_LANE_ROWS;
    for var C := 0 to FColumns.Count - 1 do
    begin
      var LN := Length(CardsInCell(FColumns[C], I));
      if LN > LMax then
      begin
        LMax := LN;
      end;
    end;

    FLaneTop[I] := LY;
    FLaneHeight[I] := LHeadH + LPad * 2 + LMax * LH + (LMax - 1) * LGap;

    Inc(LY, FLaneHeight[I]);
  end;

  UpdateContentSize;
end;

procedure TKanban.SetSelectedCard(ACard: TKanbanCard);
begin
  if FSelected = ACard then
  begin
    Exit;
  end;

  FSelected := ACard;
  Invalidate;
end;

procedure TKanban.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;

  { 주의: 없으면 화살표가 대화상자 처리로 새어 나가 KeyDown 에 오지 않는다.
    Tab 은 달라 하지 않는다 — 보드를 <b>빠져나가는</b> 것이 맞다. }
  AMsg.Result := AMsg.Result or DLGC_WANTARROWS;
end;

procedure TKanban.MoveCardSelection(ADeltaCol, ADeltaRow: Integer);

  { 열의 카드를 화면에 놓인 차례로 — 레인별로 위에서 아래로. 주의: 컬렉션 차례는 레인이 섞여 있어 화면과 다르다 —
    그대로 쓰면 ↓ 가 다른 레인으로 뛰고 위로 가기도 했다. }
  function VisualCards(AColumn: TKanbanColumn): TArray<TKanbanCard>;
  begin
    Result := nil;
    for var L := 0 to LaneCount - 1 do
    begin
      Result := Result + CardsInCell(AColumn, L);
    end;
  end;

  function IndexIn(const ACards: TArray<TKanbanCard>; ACard: TKanbanCard): Integer;
  begin
    for var I := 0 to High(ACards) do
    begin
      if ACards[I] = ACard then
      begin
        Exit(I);
      end;
    end;

    Result := -1;
  end;

begin
  if FColumns.Count = 0 then
  begin
    Exit;
  end;

  { 지금 선택이 어느 열인지 되짚는다. 선택이 없으면 첫 카드에서 시작한다. }
  var LCol := -1;
  if Assigned(FSelected) then
  begin
    { 주의: TCollection 에는 IndexOf 가 없다 — 항목이 어느 컬렉션에 속하는지 안다(Collection). }
    for var C := 0 to FColumns.Count - 1 do
    begin
      if FSelected.Collection = FColumns[C].Cards then
      begin
        LCol := C;

        Break;
      end;
    end;
  end;

  if LCol < 0 then
  begin
    { 선택이 없다 — 카드가 있는 첫 열의 화면상 첫 카드로. }
    for var C := 0 to FColumns.Count - 1 do
    begin
      var LCards := VisualCards(FColumns[C]);
      if not FColumns[C].Collapsed and (Length(LCards) > 0) then
      begin
        SetSelectedCard(LCards[0]);

        Exit;
      end;
    end;

    Exit;
  end;

  if ADeltaCol <> 0 then
  begin
    { 열 이동 — 접힌 열과 빈 열은 건너뛴다(화면에 놓을 자리가 없다). 같은 레인의 같은 높이로 가고, 그 레인이 비었거나
      모자라면 화면상 같은 높이(모자라면 마지막)로 간다. }
    var LLane := LaneOfCard(FSelected);
    var LCell := CardsInCell(FColumns[LCol], LLane);
    var LPosInCell := Max(0, IndexIn(LCell, FSelected));
    var LPosVisual := Max(0, IndexIn(VisualCards(FColumns[LCol]), FSelected));

    var LNext := LCol;
    repeat
      LNext := LNext + ADeltaCol;
      if (LNext < 0) or (LNext >= FColumns.Count) then
      begin
        Exit;
      end;
    until (not FColumns[LNext].Collapsed) and (FColumns[LNext].Cards.Count > 0);

    var LTargetCell := CardsInCell(FColumns[LNext], LLane);
    if Length(LTargetCell) > 0 then
    begin
      SetSelectedCard(LTargetCell[Min(LPosInCell, High(LTargetCell))]);
    end
    else
    begin
      var LTargetCards := VisualCards(FColumns[LNext]);
      SetSelectedCard(LTargetCards[Min(LPosVisual, High(LTargetCards))]);
    end;

    Exit;
  end;

  if ADeltaRow <> 0 then
  begin
    var LCards := VisualCards(FColumns[LCol]);
    var LTarget := IndexIn(LCards, FSelected) + ADeltaRow;
    if (LTarget < 0) or (LTarget > High(LCards)) then
    begin
      Exit;   { 끝에서 멈춘다 — 순환하면 어디로 갔는지 알기 어렵다 }
    end;

    SetSelectedCard(LCards[LTarget]);
  end;
end;

function TKanban.ArrowKeysMoveSelection: Boolean;
begin
  { 주의: 방향키는 카드 선택을 옮긴다. 이것을 알리지 않으면 스크롤 기반이 방향키를 먼저 먹어, 아래 KeyDown 의
    선택 이동이 한 번도 돌지 않는다 — 키보드로는 카드를 고를 수 없게 된다. }
  Result := True;
end;

procedure TKanban.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited KeyDown(AKey, AShift);

  { 주의: 이동은 <b>선택이 없어도</b> 동작해야 한다 — 그래야 키보드로 보드에 처음 들어왔을 때
    첫 카드를 잡을 수 있다. F2·Delete 는 선택이 있어야 뜻이 있으므로 아래에서 거른다. }
  case AKey of
    VK_LEFT:
      begin
        AKey := 0;
        MoveCardSelection(-1, 0);

        Exit;
      end;

    VK_RIGHT:
      begin
        AKey := 0;
        MoveCardSelection(1, 0);

        Exit;
      end;

    VK_UP:
      begin
        AKey := 0;
        MoveCardSelection(0, -1);

        Exit;
      end;

    VK_DOWN:
      begin
        AKey := 0;
        MoveCardSelection(0, 1);

        Exit;
      end;
  end;

  if not Assigned(FSelected) then
  begin
    Exit;
  end;

  case AKey of
    VK_F2:
    begin
      AKey := 0;
      BeginCardEdit(FSelected);
    end;

    VK_DELETE:
    begin
      var LHandled := False;
      if Assigned(FOnDeleteRequest) then
      begin
        AKey := 0;
        FOnDeleteRequest(Self, FSelected, LHandled);
      end;

      if not LHandled and FAllowCardDelete then
      begin
        AKey := 0;
        DeleteCard(FSelected);
      end;
    end;
  end;
end;

procedure TKanban.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseDown(AButton, AShift, AX, AY);

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 주의: 스크롤바를 잡은 것은 보드를 누른 것이 아니다 — 이 가드가 없으면 스크롤 썸을 끄는 동안
    그 아래 카드가 선택되고 드래그까지 시작된다(형제 컨트롤은 모두 이 가드를 둔다). }
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 주의: <b>포커스를 가져온다.</b> 이것이 없어서 두 가지가 조용히 망가져 있었다:
    ①앞선 컨트롤(체크박스·인라인 편집기)에 포커스가 있으면 <b>첫 클릭이 포커스 이동으로
      소비된 것처럼</b> 보여 "카드가 잘 안 잡힌다 / 다시 클릭하면 된다" 가 된다.
    ②F2·Delete 키 처리(KeyDown)를 만들어 두고도 <b>키가 오지 않아 죽은 코드</b>였다. }
  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  { 주의: 여기서 호버를 갱신하지 <b>않는다</b>. 갱신하면 <b>화면에 보이지도 않던 ×</b> 가
    눌리게 된다 — 단추 판정은 "누른 시점에 <b>보이던</b> 것" 기준이어야 한다.
    마우스를 올려야 단추가 나타나므로 정상 경로에서는 이미 MouseMove 가 지나갔다. }

  { 편집 중이었으면 먼저 확정한다 — 보드를 누른 것은 편집을 끝내겠다는 뜻이다. }
  EndCardEdit(True);

  { 주의: 카드 단추를 <b>드래그보다 먼저</b> 본다 — 여기서 빠져나가지 않으면 단추를 누른 손이
    그대로 드래그로 넘어가 카드가 딸려 온다. }
  var LHit := CardAt(AX, AY);
  var LBtn := kcbDelete;
  if Assigned(LHit) and CardButtonAt(AX, AY, LHit, LBtn) then
  begin
    FSelected := LHit;

    if LBtn = kcbDelete then
    begin
      { 다른 삭제 경로와 <b>같은 길</b>을 지난다 — 가로채기·거부 훅이 한 벌로 유지된다. }
      var LHandled := False;
      if Assigned(FOnDeleteRequest) then
      begin
        FOnDeleteRequest(Self, LHit, LHandled);
      end;

      if not LHandled and FAllowCardDelete then
      begin
        DeleteCard(LHit);
      end;
    end
    else
    begin
      { 고치기도 마찬가지 — BeginCardEdit 안에서 OnEditRequest 를 먼저 묻는다. }
      BeginCardEdit(LHit);
    end;

    Exit;
  end;

  { 열 머리글의 [+] — 빈 카드를 만들고 곧바로 이름을 받는다. }
  var LAddCol := AddButtonAt(AX, AY);
  if LAddCol >= 0 then
  begin
    var LLaneKey := '';
    if FLanes.Count > 0 then
    begin
      LLaneKey := FLanes[0].Key;
    end;

    { 앱이 자기 방식으로 일감을 받겠다면 여기서 넘긴다. }
    var LHandled := False;
    if Assigned(FOnAddRequest) then
    begin
      FOnAddRequest(Self, FColumns[LAddCol], LLaneKey, LHandled);
    end;

    if not LHandled then
    begin
      var LNew := AddCard(FColumns[LAddCol], '', LLaneKey);
      if Assigned(LNew) then
      begin
        FSelected := LNew;
        BeginCardEdit(LNew);
      end;
    end;

    Exit;
  end;

  { 날아가던 카드가 있으면 즉시 정리한다 — 두 장이 동시에 떠 있으면 어느 것이 진짜인지 알 수 없다. }
  if FFlyActive then
  begin
    TAnimate.Stop(Self);
    FFlyActive := False;
    FFlyCard := nil;
  end;

  var LCard := CardAt(AX, AY);

  FDragCard := nil;
  FDragging := False;
  FDragStartX := AX;
  FDragStartY := AY;

  { 주의: 키보드 경로와 <b>같은 메서드</b>를 쓴다 — 여기서 FSelected 를 직접 대입하면
    선택 규칙이 두 벌이 되어 한쪽만 고쳐지는 날이 온다. }
  SetSelectedCard(LCard);

  if Assigned(LCard) then
  begin
    { 주의: 클릭 이벤트는 <b>선택이 바뀌지 않아도</b> 난다 — 같은 카드를 다시 눌러도
      "눌렀다" 는 사실은 그대로다. 그래서 SetSelectedCard 안이 아니라 여기서 부른다. }
    DoCardClick(LCard);

    if FAllowDrag then
    begin
      FDragCard := LCard;

      { 집은 카드의 지금 자리를 기억한다 — 뜬 카드는 여기서 출발하고,
        이동이 거부되면 여기로 되돌아간다. }
      var LCol := 0;
      var LLane := 0;
      var LSlot := 0;
      if SlotOfCard(LCard, LCol, LLane, LSlot) then
      begin
        FDragOrigin := CardClientRect(LCol, LLane, LSlot);
        FDragRect := FDragOrigin;

        { 주의: 카드 <b>안에서</b> 어디를 집었는지를 기억한다 — 이 값으로 커서에 붙이면
          드래그 중 보드를 스크롤해도 카드가 손에서 미끄러지지 않는다. }
        FDragGrabX := AX - FDragOrigin.Left;
        FDragGrabY := AY - FDragOrigin.Top;
      end
      else
      begin
        { 자리를 못 찾으면 끌지 않는다 — 지난 드래그의 좌표가 남아 있어 엉뚱한 데서
          카드가 떠오른다(조용히 잘못 그려지는 쪽이 더 나쁘다). }
        FDragCard := nil;
      end;
    end;
  end;
end;

procedure TKanban.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseMove(AShift, AX, AY);

  if not Assigned(FDragCard) then
  begin
    UpdateHover(AX, AY);

    Exit;
  end;

  { 손이 조금 떨린 것을 드래그로 보지 않는다. }
  if not FDragging then
  begin
    if (Abs(AX - FDragStartX) <= MulDiv(KB_DRAG_THRESHOLD, CurrentPPI, 96)) and
       (Abs(AY - FDragStartY) <= MulDiv(KB_DRAG_THRESHOLD, CurrentPPI, 96)) then
    begin
      Exit;
    end;

    FDragging := True;

    { 집는 순간 살짝 커진다 — 종이를 들어 올린 느낌. 짧게(120ms) 준다. }
    FDragScale := 1.0;
    TAnimate.Run(Self, 120, ekOutCubic,
      procedure(AEased: Single)
      begin
        FDragScale := 1.0 + 0.04 * AEased;
        Invalidate;
      end);
  end;

  { 주의: 뜬 카드는 <b>이징 없이</b> 커서를 그대로 따라간다 — 여기에 애니메이션을 걸면
    손보다 늦게 따라와 무겁게 느껴진다. 애니메이션은 집기·안착·되돌아가기에만 쓴다.
    주의: 위치는 <b>커서 기준</b>으로 잡는다(집었을 때 자리 + 이동량이 아니라) — 그래야 드래그
    도중 휠로 보드를 스크롤해도 카드가 손에서 어긋나지 않는다. }
  FDragRect := Rect(AX - FDragGrabX, AY - FDragGrabY,
    AX - FDragGrabX + FDragOrigin.Width, AY - FDragGrabY + FDragOrigin.Height);

  HitTestCell(AX, AY, FDropColumn, FDropLane, FDropIndex, True);

  Invalidate;
end;

procedure TKanban.CancelPointerTracking;
begin
  inherited;

  { 주의: 카드를 끄는 도중 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 뜬 카드가
    버튼 없이도 커서를 따라다니고, 다음 클릭은 놓기가 아니라 카드를 그 자리에 버린다. 끌기를 <b>취소</b>로 끝낸다 —
    아무것도 옮기지 않는다. }
  if (FDragCard <> nil) or FDragging then
  begin
    FDragCard := nil;
    FDragging := False;
    FDragScale := 1.0;
    FDropColumn := -1;
    FDropLane := -1;
    FDropIndex := -1;
    Invalidate;
  end;
end;

procedure TKanban.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseUp(AButton, AShift, AX, AY);

  var LCard := FDragCard;
  var LWasDragging := FDragging;
  var LCol := FDropColumn;
  var LLane := FDropLane;
  var LIndex := FDropIndex;
  var LRelease := FDragRect;

  FDragCard := nil;
  FDragging := False;
  FDragScale := 1.0;
  FDropColumn := -1;
  FDropLane := -1;
  FDropIndex := -1;

  if not (LWasDragging and Assigned(LCard)) then
  begin
    Exit;
  end;

  { 되돌아갈 자리는 <b>지금</b> 다시 잰다 — 끄는 동안 보드가 스크롤됐을 수 있다. }
  var LBackCol := 0;
  var LBackLane := 0;
  var LBackSlot := 0;
  var LBack := LRelease;
  if SlotOfCard(LCard, LBackCol, LBackLane, LBackSlot) then
  begin
    LBack := CardClientRect(LBackCol, LBackLane, LBackSlot);
  end;

  { 보드 밖에 놓았으면 제자리로 되돌린다. }
  if (LCol < 0) or (LCol >= FColumns.Count) then
  begin
    FlyTo(LCard, LRelease, LBack);
    Exit;
  end;

  var LLaneKey := '';
  if (FLanes.Count > 0) and (LLane >= 0) and (LLane < FLanes.Count) then
  begin
    LLaneKey := FLanes[LLane].Key;
  end;

  if not MoveCard(LCard, FColumns[LCol], LLaneKey, LIndex) then
  begin
    { 주의: 거부됐을 때 <b>제자리로 되돌아가는 움직임</b>이 곧 설명이다 — 아무 일도 일어나지
      않으면 사용자는 컨트롤이 먹통이라고 읽는다. }
    FlyTo(LCard, LRelease, LBack);
    Exit;
  end;

  { 옮겨졌다 — 놓은 자리에서 최종 칸으로 날려 보내 어디에 앉았는지 눈으로 잇게 한다. }
  var LNewCol := 0;
  var LNewLane := 0;
  var LNewSlot := 0;
  if SlotOfCard(LCard, LNewCol, LNewLane, LNewSlot) then
  begin
    FlyTo(LCard, LRelease, CardClientRect(LNewCol, LNewLane, LNewSlot));
    Exit;
  end;

  Invalidate;
end;

function TKanban.MoveCard(ACard: TKanbanCard; AToColumn: TKanbanColumn;
  const AToLane: string = ''; AIndex: Integer = -1): Boolean;
begin
  Result := False;

  if not Assigned(ACard) or not Assigned(AToColumn) then
  begin
    Exit;
  end;

  { 떠나기 전 자리를 <b>먼저</b> 잡아 둔다 — 옮기고 나면 알 수 없다. }
  var LInfo: TKanbanMoveInfo;
  LInfo.Card := ACard;
  LInfo.FromColumn := ACard.Column;
  LInfo.ToColumn := AToColumn;
  LInfo.FromLane := ACard.Lane;
  LInfo.ToLane := AToLane;
  LInfo.ToIndex := AIndex;
  LInfo.FromIndex := -1;

  var LOldCol := 0;
  var LOldLane := 0;
  var LOldSlot := 0;
  if SlotOfCard(ACard, LOldCol, LOldLane, LOldSlot) then
  begin
    LInfo.FromIndex := LOldSlot;
  end;

  var LFrom := LInfo.FromColumn;

  if not DoCardMoving(LInfo) then
  begin
    Exit;
  end;

  { 같은 칸 안에서의 자리 옮김과 다른 열로의 이동을 한 경로로 처리한다 —
    두 갈래로 나누면 한쪽만 이벤트가 빠지는 일이 생긴다. }
  if FLanes.Count > 0 then
  begin
    ACard.Lane := AToLane;
  end;

  if LFrom <> AToColumn then
  begin
    Inc(FSuppressCardRemoving);
    try
      ACard.Collection := AToColumn.Cards;
    finally
      Dec(FSuppressCardRemoving);
    end;
  end;

  { 목표 자리 계산 — 같은 레인에 있는 카드들 사이에서 몇 번째인지로 정한다. }
  var LSiblings := CardsInCell(AToColumn, LaneOfCard(ACard));
  var LTargetIdx := AIndex;
  if (LTargetIdx < 0) or (LTargetIdx > High(LSiblings)) then
  begin
    ACard.Index := AToColumn.Cards.Count - 1;
  end
  else
  begin
    { 형제 카드의 실제 인덱스 앞으로 끼워 넣는다(레인이 섞여 있어 슬롯 ≠ 인덱스다). }
    var LAnchor := LSiblings[LTargetIdx];
    if LAnchor <> ACard then
    begin
      ACard.Index := LAnchor.Index;
    end;
  end;

  Layout;
  Invalidate;

  { 실제로 앉은 자리를 다시 재어 알린다 — 요청한 자리와 다를 수 있다(끝으로 밀린 경우 등). }
  var LNewCol := 0;
  var LNewLane := 0;
  var LNewSlot := 0;
  if SlotOfCard(ACard, LNewCol, LNewLane, LNewSlot) then
  begin
    LInfo.ToIndex := LNewSlot;
  end;

  DoCardMoved(LInfo);

  Result := True;
end;

procedure TKanban.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.SetFont(Font.Name, Font.Size);

  var LBg := PlainColor;
  if (LBg = clNone) or (LBg = clDefault) then
  begin
    { 시트(background-color)가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로 }
    ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  end;

  D2D.FillRect(ClientRect, LBg);

  var LHeadH := MulDiv(FHeaderHeight, CurrentPPI, 96);
  var LPad := MulDiv(KB_PAD_96, CurrentPPI, 96);
  var LLaneHeadH := 0;
  if FLanes.Count > 0 then
  begin
    LLaneHeadH := MulDiv(KB_LANE_HEAD_96, CurrentPPI, 96);
  end;

  { ── 레인 띠와 머리글 (왼쪽 고정, 세로로만 스크롤) ── }
  for var L := 0 to LaneCount - 1 do
  begin
    var LTop := LHeadH + FLaneTop[L] - ScrollTop;
    var LBottom := LTop + FLaneHeight[L];
    if (LBottom < LHeadH) or (LTop > Height) then
    begin
      Continue;
    end;

    { 띠 색이 지정돼 있으면 그 색으로, 아니면 홀수 레인만 옅은 배경으로 구분한다. }
    var LBand := clNone;
    if FLanes.Count > 0 then
    begin
      LBand := FLanes[L].Color;
    end;

    if (LBand <> clNone) and (LBand <> clDefault) then
    begin
      D2D.FillRect(Rect(0, Max(LTop, LHeadH), Width, LBottom), LBand);
    end
    else
    if Odd(L) then
    begin
      D2D.FillRect(Rect(0, Max(LTop, LHeadH), Width, LBottom), Theme('bg.secondary'));
    end;

    D2D.DrawHLine(0, Width, LTop, Theme('border.subtle'), 0.5);

    if FLanes.Count > 0 then
    begin
      D2D.DrawTextRect(Rect(LPad, LTop + LPad, BoardLeft - LPad, LTop + LPad + LLaneHeadH),
        FLanes[L].Caption, taLeftJustify, Theme('text.secondary'));
    end;
  end;

  { ── 열 ── }
  for var C := 0 to FColumns.Count - 1 do
  begin
    var LColumn := FColumns[C];
    var LLeft := ColumnLeft(C) - ScrollLeft;
    var LW := ColumnWidthOf(C);
    if (LLeft + LW < BoardLeft) or (LLeft > Width) then
    begin
      Continue;
    end;

    { ── 열 본문 배경 ──
      주의: 레인은 <b>가로</b> 띠라 옅게 칠해 두었다. 열까지 진하게 칠하면 두 축이 서로를
      덮어 어느 쪽도 읽히지 않는다 — 그래서 열은 <b>알파로 얹고</b> 세로 구분선을 둔다. }
    var LBodyRect := Rect(LLeft, LHeadH, LLeft + LW, Height);

    var LDrawn := False;
    if Assigned(FOnDrawColumn) then
    begin
      FOnDrawColumn(Self, D2D, LColumn, LBodyRect, LDrawn);
    end;

    if not LDrawn then
    begin
      if (LColumn.Color <> clNone) and (LColumn.Color <> clDefault) then
      begin
        D2D.FillRect(LBodyRect, LColumn.Color, 0.12);
      end;

      { 색을 지정하지 않아도 <b>열이 구분되어야</b> 한다 — 구분선은 언제나 그린다. }
      D2D.DrawVLine(LLeft - MulDiv(FColumnGap, CurrentPPI, 96) div 2, LHeadH, Height,
        Theme('border.subtle'), 0.5);

      if C = FColumns.Count - 1 then
      begin
        D2D.DrawVLine(LLeft + LW + MulDiv(FColumnGap, CurrentPPI, 96) div 2, LHeadH, Height,
          Theme('border.subtle'), 0.5);
      end;
    end;

    { 머리글 — 위에 고정. }
    var LHeadColor := LColumn.Color;
    if (LHeadColor = clNone) or (LHeadColor = clDefault) then
    begin
      LHeadColor := Theme('bg.card');
    end;

    D2D.FillRect(Rect(LLeft, 0, LLeft + LW, LHeadH), LHeadColor);
    D2D.DrawHLine(LLeft, LLeft + LW, LHeadH - 1, Theme('border.subtle'), 0.5);

    if LColumn.Collapsed then
    begin
      { 접힌 열은 폭이 좁아 가로로는 글자가 들어가지 않는다 — 개수만 적는다. }
      D2D.DrawTextRect(Rect(LLeft, 0, LLeft + LW, LHeadH),
        IntToStr(LColumn.Cards.Count), taCenter, Theme('text'));
      Continue;
    end;

    var LTitle := LColumn.Caption;
    if FShowCardCount then
    begin
      if LColumn.WipLimit > 0 then
      begin
        LTitle := Format('%s  (%d/%d)', [LTitle, LColumn.Cards.Count, LColumn.WipLimit]);
      end
      else
      begin
        LTitle := Format('%s  (%d)', [LTitle, LColumn.Cards.Count]);
      end;
    end;

    { 주의: WIP 를 넘으면 머리글을 경고색으로 — 토큰은 status.danger 다('error' 라는 토큰은 없다). }
    var LTitleColor := Theme('text');
    if LColumn.IsOverWip then
    begin
      LTitleColor := Theme('status.danger');
    end;

    { [+] 자리를 비워 두고 제목을 적는다 — 겹치면 제목이 단추 밑으로 들어간다. }
    var LTitleRight := LLeft + LW - LPad;
    var LAddRect := AddButtonRect(C);
    if not LAddRect.IsEmpty then
    begin
      LTitleRight := LAddRect.Left - LPad;
    end;

    D2D.DrawTextRect(Rect(LLeft + LPad, 0, LTitleRight, LHeadH),
      LTitle, taLeftJustify, LTitleColor);

    if not LAddRect.IsEmpty then
    begin
      D2D.DrawPlus(LAddRect.CenterPoint.X, LAddRect.CenterPoint.Y,
        LAddRect.Width * 2 div 3, Theme('text.secondary'), 1.0, 1.4);
    end;

    { 카드 — 레인마다. }
    for var L := 0 to LaneCount - 1 do
    begin
      var LCards := CardsInCell(LColumn, L);
      for var I := 0 to High(LCards) do
      begin
        var LRect := ContentToClient(CardRectOf(C, L, I));

        if (LRect.Bottom < LHeadH) or (LRect.Top > Height) then
        begin
          Continue;
        end;

        var LCard := LCards[I];

        { 끌고 있는 카드는 원래 자리에 흐리게 남긴다 — 어디서 왔는지 보여야 한다. }
        var LAlpha := 1.0;
        var LState: TKanbanCardStates := [];
        if LCard = FSelected then
        begin
          Include(LState, kcsSelected);

          { 주의: 키보드 포커스 표시 — 선택 테두리와 <b>따로</b> 그린다. 보드가 포커스를
            갖고 있을 때만 나오므로, 화살표로 옮기는 중임이 한눈에 보인다.
            (선택은 포커스를 잃어도 남지만, 포커스 사각은 사라지는 것이 맞다.) }
          if Focused then
          begin
            D2D.DrawFocusRect(LRect, Theme('accent'));
          end;
        end;

        if (LCard = FHoverCard) and not FDragging then
        begin
          Include(LState, kcsHovered);
        end;

        if FDragging and (LCard = FDragCard) then
        begin
          LAlpha := 0.25;
          Include(LState, kcsDragged);
        end;

        DrawCard(LCard, LRect, LState, LAlpha, False);

        { 단추는 카드 <b>위</b>에 그린다 — OwnerDraw 가 카드를 다 그린 뒤라야 가려지지 않는다.
          끌고 있는 카드에는 그리지 않는다(그때 지우거나 고칠 일은 없다). }
        if not (kcsDragged in LState) and ShouldShowButtons(LCard) then
        begin
          for var LB := Low(TKanbanCardButton) to High(TKanbanCardButton) do
          begin
            if not (LB in FCardButtons) then
            begin
              Continue;
            end;

            var LBRect := CardButtonRect(LRect, LB);
            var LBCX := LBRect.CenterPoint.X;
            var LBCY := LBRect.CenterPoint.Y;
            var LHot := (LCard = FHoverCard) and FHoverOnButton and (FHoverButton = LB);

            var LGlyph := Theme('text.secondary');
            var LGlyphAlpha: Single := 0.6;

            if LHot then
            begin
              var LHotColor := Theme('accent');
              if LB = kcbDelete then
              begin
                LHotColor := Theme('status.danger');
              end;

              D2D.FillCircle(LBCX, LBCY, LBRect.Width div 2, LHotColor, 0.25);
              LGlyph := LHotColor;
              LGlyphAlpha := 1.0;
            end;

            if LB = kcbDelete then
            begin
              { 주의: 두께는 3단계(STROKE_THIN/THICK/THICKER) 중에서 고른다 — 1.2 같은
                임의값을 쓰지 않는다. 강약은 두께가 아니라 알파(LGlyphAlpha)의 몫이다.
                같은 역할의 닫기 글리프(Vcl.Grid 칩 ×, SCDock 패널 ×)도 THIN 을 쓴다. }
              D2D.DrawClose(LBCX, LBCY, MulDiv(5, CurrentPPI, 96), LGlyph, LGlyphAlpha, STROKE_THIN);
            end
            else
            begin
              { … — 전용 글리프가 없어 점 셋으로 그린다(가로 말줄임 모양). }
              var LDot := MulDiv(3, CurrentPPI, 96) div 2;
              if LDot < 1 then
              begin
                LDot := 1;
              end;

              var LStep := MulDiv(4, CurrentPPI, 96);
              for var LI := -1 to 1 do
              begin
                D2D.FillCircle(LBCX + LI * LStep, LBCY, LDot, LGlyph, LGlyphAlpha);
              end;
            end;
          end;
        end;
      end;
    end;
  end;

  { ── 놓일 자리 표시 ── }
  if FDragging and (FDropColumn >= 0) and (FDropColumn < FColumns.Count) then
  begin
    var LSlot := FDropIndex;
    if LSlot < 0 then
    begin
      LSlot := 0;
    end;

    var LMark := ContentToClient(CardRectOf(FDropColumn, FDropLane, LSlot));

    D2D.FillRect(Rect(LMark.Left, LMark.Top - MulDiv(2, CurrentPPI, 96), LMark.Right,
      LMark.Top + System.Math.Max(1, MulDiv(1, CurrentPPI, 96))), Theme('accent'));
  end;

  { ── 떠 있는 카드 — 맨 위에, 살짝 키워서 ── }
  if FDragging and Assigned(FDragCard) then
  begin
    var LFloat := FDragRect;

    { 배율은 <b>가운데를 기준</b>으로 넓힌다 — 왼쪽 위를 기준으로 하면 커질 때
      커서와 카드의 관계가 어긋난다. }
    var LGrowW := Round(LFloat.Width * (FDragScale - 1.0) / 2);
    var LGrowH := Round(LFloat.Height * (FDragScale - 1.0) / 2);
    InflateRect(LFloat, LGrowW, LGrowH);

    var LFloatState: TKanbanCardStates := [kcsFloating];
    if FDragCard = FSelected then
    begin
      Include(LFloatState, kcsSelected);
    end;

    DrawCard(FDragCard, LFloat, LFloatState, 1.0, True);
  end;

  { ── 놓은 뒤 날아가는 카드 ── }
  if FFlyActive and Assigned(FFlyCard) then
  begin
    DrawCard(FFlyCard, FFlyRect, [kcsFlying], 1.0, True);
  end;
end;

function TKanban.PreparePrint(const APage: TPrintPageInfo): Integer;
const
  PRINT_COL_W = 150;
begin
  FPrintColsPerPage := 0;

  if FColumns.Count = 0 then
  begin
    Exit(0);
  end;

  FPrintColsPerPage := Trunc(APage.ContentRect.Width / PRINT_COL_W);
  if FPrintColsPerPage <= 0 then
  begin
    Exit(0);
  end;

  Result := (FColumns.Count + FPrintColsPerPage - 1) div FPrintColsPerPage;
end;

procedure TKanban.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_COL_W = 150;
  PRINT_ROW_H = 16;
  PRINT_FONT_PT = 9;
  PRINT_PAD = 4;
begin
  if FPrintColsPerPage <= 0 then
  begin
    Exit;
  end;

  ACanvas.SetFont(Font.Name, PRINT_FONT_PT);

  var LFirst := (APage.PageIndex - 1) * FPrintColsPerPage;
  var LLast := LFirst + FPrintColsPerPage - 1;
  if LLast >= FColumns.Count then
  begin
    LLast := FColumns.Count - 1;
  end;

  { 열 머리글 — 페이지마다 반복한다(두 번째 장부터 무슨 단계인지 알 수 없으면 보드가 아니다). }
  var LY := APage.ContentRect.Top;
  for var C := LFirst to LLast do
  begin
    var LX := APage.ContentRect.Left + (C - LFirst) * PRINT_COL_W;
    ACanvas.DrawText(FColumns[C].Caption, LX + PRINT_PAD, LY, TColorArgb.FromColor(clBlack));
  end;

  LY := LY + PRINT_ROW_H;
  ACanvas.DrawLine(APage.ContentRect.Left, LY - 2, APage.ContentRect.Right, LY - 2,
    TColorArgb.FromColor(clBlack), 0.7);

  { 레인마다 — 레인 이름을 한 줄 적고 그 아래에 카드 제목을 나열한다.
    주의: 종이에서는 카드를 상자로 그리지 않고 <b>목록</b>으로 편다 — 화면 배치를 그대로 옮기면
    빈 칸이 지면의 대부분을 차지한다. }
  for var L := 0 to LaneCount - 1 do
  begin
    if FLanes.Count > 0 then
    begin
      if LY + PRINT_ROW_H > APage.ContentRect.Bottom then
      begin
        Break;
      end;

      ACanvas.DrawText(FLanes[L].Caption, APage.ContentRect.Left, LY,
        TColorArgb.FromColor(clGray));
      LY := LY + PRINT_ROW_H;
    end;

    var LRow := 0;
    var LMore := True;
    while LMore do
    begin
      LMore := False;

      if LY + PRINT_ROW_H > APage.ContentRect.Bottom then
      begin
        Break;
      end;

      for var C := LFirst to LLast do
      begin
        var LCards := CardsInCell(FColumns[C], L);
        if LRow > High(LCards) then
        begin
          Continue;
        end;

        LMore := True;

        var LX := APage.ContentRect.Left + (C - LFirst) * PRINT_COL_W;
        ACanvas.DrawText(LCards[LRow].Caption, LX + PRINT_PAD, LY,
          TColorArgb.FromColor(clBlack));
      end;

      if LMore then
      begin
        LY := LY + PRINT_ROW_H;
      end;

      Inc(LRow);
    end;

    LY := LY + PRINT_ROW_H div 2;
  end;
end;

procedure TKanban.Resize;
begin
  inherited Resize;

  Layout;
end;

procedure TKanban.SetAllowDrag(AValue: Boolean);
begin
  if FAllowDrag <> AValue then
  begin
    FAllowDrag := AValue;

    if not FAllowDrag then
    begin
      FDragCard := nil;
      FDragging := False;
    end;
  end;
end;

procedure TKanban.SetCardGap(AValue: Integer);
begin
  if FCardGap <> AValue then
  begin
    FCardGap := AValue;
    Layout;
    Invalidate;
  end;
end;

procedure TKanban.SetCardHeight(AValue: Integer);
begin
  if AValue < 24 then
  begin
    AValue := 24;
  end;

  if FCardHeight <> AValue then
  begin
    FCardHeight := AValue;
    Layout;
    Invalidate;
  end;
end;

procedure TKanban.SetCardStyle(AValue: TKanbanCardStyle);
begin
  FCardStyle.Assign(AValue);
end;

procedure TKanban.StyleChanged(ASender: TObject);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 여백이 바뀌면 글자 자리가 달라질 뿐 칸 크기는 그대로다 — 그래도 배치를 다시 재는 편이
    안전하다(카드 높이는 CardHeight 가 정한다). }
  if FCardStyle.LastChange = pcRelayout then
  begin
    Layout;
  end;

  Invalidate;
end;

procedure TKanban.SetCardTemplate(const AValue: string);
begin
  if FCardTemplate <> AValue then
  begin
    FCardTemplate := AValue;
    Invalidate;
  end;
end;

procedure TKanban.SetColumnGap(AValue: Integer);
begin
  if FColumnGap <> AValue then
  begin
    FColumnGap := AValue;
    Layout;
    Invalidate;
  end;
end;

procedure TKanban.SetColumns(AValue: TKanbanColumns);
begin
  FColumns.Assign(AValue);
end;

procedure TKanban.SetColumnWidth(AValue: Integer);
begin
  if AValue < 60 then
  begin
    AValue := 60;
  end;

  if FColumnWidth <> AValue then
  begin
    FColumnWidth := AValue;
    Layout;
    Invalidate;
  end;
end;

procedure TKanban.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 16 then
  begin
    AValue := 16;
  end;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    Layout;
    Invalidate;
  end;
end;

procedure TKanban.SetLaneHeaderWidth(AValue: Integer);
begin
  if AValue < 24 then
  begin
    AValue := 24;
  end;

  if FLaneHeaderWidth <> AValue then
  begin
    FLaneHeaderWidth := AValue;
    Layout;
    Invalidate;
  end;
end;

procedure TKanban.SetLanes(AValue: TKanbanLanes);
begin
  FLanes.Assign(AValue);
end;

procedure TKanban.SetCardButtons(AValue: TKanbanCardButtons);
begin
  if FCardButtons <> AValue then
  begin
    FCardButtons := AValue;
    Invalidate;
  end;
end;

procedure TKanban.SetCardButtonStyle(AValue: TKanbanCardButtonStyle);
begin
  if FCardButtonStyle <> AValue then
  begin
    FCardButtonStyle := AValue;
    Invalidate;
  end;
end;

procedure TKanban.SetShowAddButton(AValue: Boolean);
begin
  if FShowAddButton <> AValue then
  begin
    FShowAddButton := AValue;
    Invalidate;
  end;
end;

procedure TKanban.SetShowCardCount(AValue: Boolean);
begin
  if FShowCardCount <> AValue then
  begin
    FShowCardCount := AValue;
    Invalidate;
  end;
end;

procedure TKanban.UpdateContentSize;
begin
  var LGap := MulDiv(FColumnGap, CurrentPPI, 96);

  var LW := BoardLeft + LGap;
  for var I := 0 to FColumns.Count - 1 do
  begin
    Inc(LW, ColumnWidthOf(I) + LGap);
  end;

  var LH := 0;
  if Length(FLaneHeight) > 0 then
  begin
    LH := FLaneTop[High(FLaneTop)] + FLaneHeight[High(FLaneHeight)];
  end;

  SetContentSize(LW, LH);
end;

{$ENDREGION}

{$REGION 'TKanban (IAccessibleControl)'}
function TKanban.DecodeUIAId(AId: Integer; out AColumn, ALane, ASlot: Integer): Boolean;
begin
  Result := False;
  AColumn := -1;
  ALane := -1;
  ASlot := -1;

  if AId < KB_UIA_COL then
  begin
    Exit;
  end;

  AColumn := AId div KB_UIA_COL - 1;
  if (AColumn < 0) or (AColumn >= FColumns.Count) then
  begin
    AColumn := -1;
    Exit;
  end;

  var LRest := AId mod KB_UIA_COL;
  if LRest = 0 then
  begin
    { 열 요소 — 레인·슬롯 없음. }
    Result := True;
    Exit;
  end;

  ALane := LRest div KB_UIA_LANE - 1;
  if (ALane < 0) or (ALane >= LaneCount) then
  begin
    ALane := -1;
    AColumn := -1;
    Exit;
  end;

  var LSlot := LRest mod KB_UIA_LANE;
  if LSlot = 0 then
  begin
    { 레인 요소. }
    Result := True;
    Exit;
  end;

  ASlot := LSlot - 1;
  Result := True;
end;

function TKanban.UIACardName(ACard: TKanbanCard): string;
begin
  Result := '';

  if not Assigned(ACard) then
  begin
    Exit;
  end;

  Result := Trim(ACard.Caption);
  if Result <> '' then
  begin
    Exit;
  end;

  { 제목이 비었으면 본문 첫 줄을 이름으로 쓴다 — 이름이 비면 스크린 리더가 "목록 항목" 이라고만
    읽어 카드를 서로 구분할 수 없다. }
  var LText := Trim(ACard.Text);
  if LText <> '' then
  begin
    var LBreak := Pos(#10, LText);
    if LBreak > 0 then
    begin
      LText := Trim(Copy(LText, 1, LBreak - 1));
    end;

    Result := LText;
    Exit;
  end;

  Result := ACard.Key;
end;

function TKanban.UIACardOf(AId: Integer): TKanbanCard;
begin
  Result := nil;

  var LCol := -1;
  var LLane := -1;
  var LSlot := -1;
  if not DecodeUIAId(AId, LCol, LLane, LSlot) then
  begin
    Exit;
  end;

  if (LLane < 0) or (LSlot < 0) then
  begin
    Exit;
  end;

  var LCards := CardsInCell(FColumns[LCol], LLane);
  if LSlot <= High(LCards) then
  begin
    Result := LCards[LSlot];
  end;
end;

function TKanban.UIAElements: TUIAElements;
begin
  Result := nil;

  if FColumns.Count = 0 then
  begin
    Exit;
  end;

  var LHeadH := MulDiv(FHeaderHeight, CurrentPPI, 96);

  var LList := TList<TUIAElement>.Create;
  try
    for var C := 0 to FColumns.Count - 1 do
    begin
      var LColumn := FColumns[C];

      var LColLeft := ColumnLeft(C) - ScrollLeft;
      var LColWidth := ColumnWidthOf(C);

      var LColElem := Default(TUIAElement);
      LColElem.Id := (C + 1) * KB_UIA_COL;
      LColElem.Role := urGroup;
      LColElem.Name := LColumn.Caption;
      if LColElem.Name = '' then
      begin
        LColElem.Name := LColumn.Key;
      end;

      if LColumn.WipLimit > 0 then
      begin
        LColElem.Value := Format('%d/%d', [LColumn.Cards.Count, LColumn.WipLimit]);
      end
      else
      begin
        LColElem.Value := IntToStr(LColumn.Cards.Count);
      end;

      LColElem.Level := 0;
      LColElem.ParentId := -1;
      LColElem.Expandable := True;
      LColElem.Expanded := not LColumn.Collapsed;
      LColElem.Patterns := [upExpandCollapse];
      LColElem.Enabled := True;
      LColElem.Col := C;
      LColElem.Row := -1;

      { 머리글 사각형 — Paint 가 그리는 자리와 같다(위에 고정, 가로로만 스크롤). }
      var LHeadTL := ClientToScreen(Point(LColLeft, 0));
      var LHeadBR := ClientToScreen(Point(LColLeft + LColWidth, LHeadH));
      LColElem.Bounds := TRect.Create(LHeadTL.X, LHeadTL.Y, LHeadBR.X, LHeadBR.Y);

      LList.Add(LColElem);

      { 주의: 접힌 열의 카드는 내지 않는다 — Paint 가 Continue 로 건너뛰는 것과 같은 규칙이다.
        접근성 트리에 있는데 화면에 없으면 스크린 리더가 없는 것을 읽는다. }
      if LColumn.Collapsed then
      begin
        Continue;
      end;

      for var L := 0 to LaneCount - 1 do
      begin
        var LParentId := LColElem.Id;
        var LCardLevel := 1;

        var LLaneTop := LHeadH + FLaneTop[L] - ScrollTop;

        if FLanes.Count > 0 then
        begin
          var LLaneElem := Default(TUIAElement);
          LLaneElem.Id := LColElem.Id + (L + 1) * KB_UIA_LANE;
          LLaneElem.Role := urGroup;
          LLaneElem.Name := FLanes[L].Caption;
          if LLaneElem.Name = '' then
          begin
            LLaneElem.Name := FLanes[L].Key;
          end;

          LLaneElem.Value := IntToStr(Length(CardsInCell(LColumn, L)));
          LLaneElem.Level := 1;
          LLaneElem.ParentId := LColElem.Id;
          LLaneElem.Enabled := True;
          LLaneElem.Col := C;
          LLaneElem.Row := L;

          { 레인 요소의 범위는 이 열 안의 그 레인이다 — 열과 레인이 만나는 칸이 실제로 카드가
            놓이는 자리이기 때문이다(레인 띠 전체가 아니다). }
          var LLaneTL := ClientToScreen(Point(LColLeft, LLaneTop));
          var LLaneBR := ClientToScreen(Point(LColLeft + LColWidth, LLaneTop + FLaneHeight[L]));
          LLaneElem.Bounds := TRect.Create(LLaneTL.X, LLaneTL.Y, LLaneBR.X, LLaneBR.Y);

          LList.Add(LLaneElem);

          LParentId := LLaneElem.Id;
          LCardLevel := 2;
        end;

        var LCards := CardsInCell(LColumn, L);
        for var S := 0 to High(LCards) do
        begin
          var LCard := LCards[S];

          var LElem := Default(TUIAElement);
          LElem.Id := LColElem.Id + (L + 1) * KB_UIA_LANE + (S + 1);
          LElem.Role := urListItem;
          LElem.Name := UIACardName(LCard);
          LElem.Value := LCard.Text;
          LElem.Level := LCardLevel;
          LElem.ParentId := LParentId;
          LElem.Enabled := True;
          LElem.Selected := LCard = FSelected;
          LElem.Focused := LElem.Selected and Focused;
          LElem.Patterns := [upInvoke, upSelectionItem];
          LElem.Col := C;
          LElem.Row := S;

          var LRect := CardClientRect(C, L, S);
          var LTL := ClientToScreen(LRect.TopLeft);
          var LBR := ClientToScreen(LRect.BottomRight);
          LElem.Bounds := TRect.Create(LTL.X, LTL.Y, LBR.X, LBR.Y);

          LList.Add(LElem);
        end;
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TKanban.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  var LCol := -1;
  var LLane := -1;
  var LSlot := -1;
  if not DecodeUIAId(AId, LCol, LLane, LSlot) then
  begin
    Exit;
  end;

  { 접었다 펴는 것은 열뿐이다 — 레인·카드는 대상이 아니다. }
  if LLane >= 0 then
  begin
    Exit;
  end;

  FColumns[LCol].Collapsed := not AExpand;
end;

procedure TKanban.UIAElementInvoke(const AId: Integer);
begin
  var LCol := -1;
  var LLane := -1;
  var LSlot := -1;
  if not DecodeUIAId(AId, LCol, LLane, LSlot) then
  begin
    Exit;
  end;

  if LSlot < 0 then
  begin
    { 열 머리글 — 클릭과 같은 시맨틱으로 접힘을 뒤집는다(레인 머리글은 대상이 아니다). }
    if LLane < 0 then
    begin
      UIAElementExpand(AId, FColumns[LCol].Collapsed);
    end;

    Exit;
  end;

  UIAElementSelect(AId);
end;

procedure TKanban.UIAElementSelect(const AId: Integer);
begin
  var LCard := UIACardOf(AId);
  if not Assigned(LCard) then
  begin
    Exit;
  end;

  { 마우스 클릭과 같은 경로를 탄다 — 선택 대입은 SetSelectedCard 한 곳에만 있다. }
  SetSelectedCard(LCard);
  DoCardClick(LCard);
end;

procedure TKanban.UIAElementToggle(const AId: Integer);
begin
  { no-op — 칸반에는 토글 항목이 없다. }
end;

function TKanban.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

function TKanban.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TKanban.UIAExpandSelf(const AExpand: Boolean);
begin
  { no-op. }
end;

procedure TKanban.UIAInvoke;
begin
  { no-op — 컨트롤 자체는 Invoke 대상이 아니다. }
end;

function TKanban.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TKanban.UIASelectionKey: NativeInt;
begin
  { 선택은 카드 <b>객체</b>다 — 포인터를 키로 쓴다(nil 이면 0). }
  Result := NativeInt(FSelected);
end;

function TKanban.UIAPatterns: TUIAPatterns;
begin
  { 루트는 선택 컨테이너 + 스크롤. upScroll 은 베이스(TScrollControl)의 IAccessibleScroll 이 처리한다. }
  Result := [upSelection, upScroll];
end;

function TKanban.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TKanban.UIARangeSetValue(const AValue: Double);
begin
  { no-op. }
end;

function TKanban.UIAReadOnly: Boolean;
begin
  Result := True;
end;

function TKanban.UIARole: TUIARole;
begin
  { 열·레인·카드가 계층을 이루므로 트리로 낸다 — 목록으로 내면 3계층이 평평해진다. }
  Result := urTree;
end;

function TKanban.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TKanban.UIASelectSelf;
begin
  { no-op. }
end;

procedure TKanban.UIASetValue(const AValue: string);
begin
  { no-op. }
end;

function TKanban.UIAValue: string;
begin
  { 컨트롤 자체는 단일 값을 갖지 않는다 — 선택은 요소 단위로 보고한다. }
  Result := '';
end;

function TKanban.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TKanban.UIAToggle;
begin
  { no-op. }
end;
{$ENDREGION}

end.
