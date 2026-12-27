/// <summary>
///   오브젝트 인스펙터 부속 다이얼로그 — TStrings 편집기, TGraphic 편집기, TCollection 편집기.
///   에디터(Vcl.Inspector.Editors)가 이 유닛을 사용한다(방향: Editors → Dialogs). 이 유닛의
///   interface 는 인스펙터 컨트롤(Vcl.Inspector.pas)이나 에디터를 참조하지 않는다(순환 방지).
///   컬렉션 다이얼로그는 중첩 인스펙터(TObjectInspector)를 쓰지만 그 참조는 implementation
///   에만 둔다(interface 에 두면 Editors → Dialogs → Vcl.Inspector → Editors 순환).
///   모든 폼은 .dfm 없이 코드로 컨트롤을 생성한다(TDialog + CreateNew).
/// </summary>
unit Vcl.Inspector.Dialogs;

interface

{$REGION 'uses'}
uses
  { 맨 앞: 여기의 TPicture·TImage 가 뒤 유닛의 것을 가리지 않는다 }
  Vcl.Base.Graphics,
  Vcl.Base.StdCtrls,
  System.SysUtils,
  System.Classes,
  System.Rtti,
  Winapi.Messages,
  Vcl.Graphics,
  Vcl.Buttons,
  Vcl.Forms,
  Vcl.ListBox,
  Vcl.Memo,
  Vcl.Panel,
  Vcl.TreeView,
  Vcl.WicImageView,
  Vcl.Inspector.Types;
{$ENDREGION}

resourcestring
  { 화면 글자는 언어 자원이다 — 박아 두면 영어로 도는 IDE 에서도 한국어로 나온다(lang 의 Vcl.Inspector.Dialogs.*). }
  SInspectorStringsTitle = '문자열 편집';
  SInspectorGraphicTitle = '그래픽 편집';
  SInspectorGraphicLoad = '불러오기';
  SInspectorGraphicSave = '저장';
  SInspectorGraphicClear = '지우기';
  SInspectorCollectionTitle = '컬렉션 편집';
  SInspectorCollectionAdd = '추가';
  SInspectorCollectionDelete = '삭제';
  SInspectorCollectionUp = '위로';
  SInspectorCollectionDown = '아래로';
  SInspectorTreeTitle = '트리 노드 편집';
  SInspectorTreeAddChild = '하위 추가';

const
  // 중첩 인스펙터에서 값이 바뀐 뒤(DisplayName 변동 가능) 목록을 다시 그리라는 자가 메시지.
  // 훅(OnItemSetValue)은 값이 기록되기 "직전" 에 발화하므로 그 자리에서 갱신하면 옛 이름을 읽는다.
  CM_INSPECTOR_COLLECTION_REFRESH = WM_USER + 731;

type
  /// <summary>
  ///   확인(mrOk) 직후 대상 객체에 반영하기 직전 호출되는 승인 콜백. False 를 반환하면 반영하지
  ///   않는다. 에디터가 인스펙터의 veto 훅(OnItemSetValue)을 여기에 연결한다.
  /// </summary>
  TInspectorApplyCheck = reference to function: Boolean;

  /// <summary>
  ///   TStrings 프로퍼티를 여러 줄 메모로 편집하는 다이얼로그.
  /// </summary>
  TInspectorStringsDialog = class(TReadyDialog)
  private
    FBtnCancel: TButton;
    FBtnOK: TButton;
    FMemo: TMemo;
    FPanelBody: TPanel;
    FPanelFooter: TPanel;

    FStrings: TStrings;
    procedure DoBtnClick(ASender: TObject);
  protected
    procedure CreateControls; override;
    procedure InitializeNewForm; override;
  public
    /// <summary>문자열 편집 다이얼로그를 만든다. AStrings 는 참조만 보관한다.</summary>
    constructor CreateFor(AStrings: TStrings); reintroduce;

    /// <summary>
    ///   문자열 편집 다이얼로그를 띄웁니다. 현재 내용을 메모에 복사해 편집하고, 확인을 누르면
    ///   AStrings 에 되돌려 씁니다(Assign). 취소하거나 AStrings 가 nil 이면 아무것도 바꾸지 않습니다.
    ///   되쓰기 중 예외가 나면(읽기 전용 리스트 등) 로깅 후 False 를 반환합니다 — 예외를 밖으로
    ///   던지지 않습니다.
    /// </summary>
    /// <param name="AStrings">편집 대상 문자열 목록(입력·출력)</param>
    /// <param name="ACanApply">
    ///   되쓰기 직전 승인 콜백(nil 허용). False 를 반환하면 되쓰기를 하지 않고 False 를 반환합니다.
    /// </param>
    /// <returns>확인을 눌러 내용이 실제로 반영되면 True</returns>
    class function Execute(AStrings: TStrings; const ACanApply: TInspectorApplyCheck = nil): Boolean;
    /// <summary>the text area (for tests)</summary>
    property Memo: TMemo read FMemo;
  end;

  /// <summary>
  ///   TGraphic(TBitmap/TIcon/TPngImage…) 프로퍼티를 미리보기·불러오기·저장·지우기로 편집하는
  ///   다이얼로그. 편집은 내부 작업 사본(TPicture)에서 이루어지며, 확인을 눌러야 대상에 반영된다.
  /// </summary>
  /// <remarks>
  ///   기반 라이브러리의 그림(<c>Vcl.Base.Graphics.TPicture</c> — TImage.Picture, 폼의 MDIBackground)도 같은 창에서
  ///   편집한다. 그것은 파일 바이트와 파일 이름을 갖는 값이라 작업 사본도 그 클래스다.
  /// </remarks>
  TInspectorGraphicDialog = class(TReadyDialog)
  private
    FBtnCancel: TButton;
    FBtnClear: TButton;
    FBtnLoad: TButton;
    FBtnOK: TButton;
    FBtnSave: TButton;
    FImage: TWicImageView;
    FPanelBody: TPanel;
    FPanelFooter: TPanel;
    FPicture: TPicture;

    FGraphic: TGraphic;
    { 기반 라이브러리의 그림을 편집할 때만: 작업 사본과 그 미리보기 }
    FFilePicture: Vcl.Base.Graphics.TPicture;
    FFileView: Vcl.Base.StdCtrls.TImage;

    procedure DoBtnClick(ASender: TObject);
    procedure DoClear;
    procedure LoadFilePicture(const AFileName: string);
    procedure DoLoad;
    procedure DoSave;
    procedure SaveFilePicture;
    procedure UpdatePreview;
  protected
    procedure CreateControls; override;
    procedure InitializeNewForm; override;
  public
    /// <summary>그래픽 편집 다이얼로그를 만든다. AGraphic 은 참조만 보관한다.</summary>
    constructor CreateFor(AGraphic: TGraphic); reintroduce; overload;
    /// <summary>기반 라이브러리의 그림을 편집하는 다이얼로그. APicture 는 작업 사본으로 복사한다.</summary>
    constructor CreateFor(APicture: Vcl.Base.Graphics.TPicture); reintroduce; overload;
    destructor Destroy; override;

    /// <summary>
    ///   그래픽 편집 다이얼로그를 띄웁니다. 현재 이미지를 작업 사본에 복사해 편집하고, 확인을
    ///   누르면 AGraphic 에 되돌려 씁니다(Assign). 취소하거나 AGraphic 이 nil 이면 아무것도
    ///   바꾸지 않습니다. 되쓰기 중 예외가 나면(포맷 변환 불가 등) 로깅 후 False 를 반환합니다 —
    ///   예외를 밖으로 던지지 않습니다.
    /// </summary>
    /// <param name="AGraphic">편집 대상 그래픽(입력·출력)</param>
    /// <param name="ACanApply">
    ///   되쓰기 직전 승인 콜백(nil 허용). False 를 반환하면 되쓰기를 하지 않고 False 를 반환합니다.
    /// </param>
    /// <returns>확인을 눌러 이미지가 실제로 반영되면 True</returns>
    class function Execute(AGraphic: TGraphic; const ACanApply: TInspectorApplyCheck = nil): Boolean; overload;
    /// <summary>기반 라이브러리의 그림을 편집한다. 고른 파일의 이름이 함께 남아 폼 파일에 <c>file("...")</c> 로 적힌다.</summary>
    class function Execute(APicture: Vcl.Base.Graphics.TPicture; const ACanApply: TInspectorApplyCheck = nil): Boolean; overload;
  end;

  /// <summary>
  ///   TCollection 프로퍼티 편집 다이얼로그(Delphi IDE 의 컬렉션 편집기 상당). 좌측 목록에서
  ///   항목을 고르고 추가/삭제/순서변경하며, 우측의 중첩 오브젝트 인스펙터로 선택된
  ///   TCollectionItem 의 프로퍼티를 편집한다.
  ///   주의: 설계: 이 다이얼로그는 컬렉션을 <b>직접(live) 편집</b> 한다 — 항목 클래스가 제각각이라
  ///   작업 사본을 안전하게 뜰 수 없기 때문이다(Delphi IDE 도 동일). 따라서 "취소" 가 없고
  ///   "닫기" 만 있으며, 승인(veto) 콜백은 다이얼로그를 열기 <b>전에</b> 한 번만 태운다.
  /// </summary>
  TInspectorCollectionDialog = class(TReadyDialog)
  private
    FBtnClose: TButton;
    FCollection: TCollection;
    FModified: Boolean;
    FOnChange: TNotifyEvent;
    FPanelBody: TPanel;
    FPanelFooter: TPanel;
    FUseEmbeddedInspector: Boolean;
    FInspectedItem: TObject;
    FOnInspectItem: TProc<TObject>;

    procedure CMRefreshItems(var AMessage: TMessage); message CM_INSPECTOR_COLLECTION_REFRESH;
    procedure DoBtnClick(ASender: TObject);
    procedure DoListKeyUp(ASender: TObject; var AKey: Word; AShift: TShiftState);
    function  InspectorSetValue(ASender: TObject; AItem: TInspectorItem; var AValue: TValue): Boolean;
    function  SelectedIndex: Integer;
  protected
    // 파생(트리 노드 편집기)이 목록 대신 다른 보기를 놓고 같은 단추·인스펙터를 쓴다.
    FBtnAdd: TButton;
    FBtnDelete: TButton;
    FBtnDown: TButton;
    FBtnUp: TButton;
    FInspector: TComponent;   // 실제 타입은 TObjectInspector — 순환 참조를 피해 TComponent 로 보관
    FList: TListBox;
    FPanelButtons: TPanel;
    FPanelLeft: TPanel;

    procedure SetInspectorTarget(AIndex: Integer);
    procedure InspectItem(AItem: TObject);
    procedure CreateControls; override;
    procedure InitializeNewForm; override;

    /// <summary>바뀌었다고 표시하고 OnChange 를 부른다.</summary>
    procedure Changed;
    procedure DoAdd; virtual;
    procedure DoDelete; virtual;
    procedure DoMove(ADelta: Integer); virtual;
    /// <summary>보기를 항목에 맞춰 다시 채운다.</summary>
    procedure RebuildList(ASelectIndex: Integer); virtual;
    procedure UpdateButtons; virtual;

    // 항목 원천 — 기본은 컬렉션. 파생(IDE 의 액션 목록 편집기 등)이 다른 목록을 같은 화면으로 편집하려고 재정의한다.
    /// <summary>항목 수.</summary>
    function ItemCount: Integer; virtual;
    /// <summary>AIndex 번째 항목 — 중첩 인스펙터가 보여 준다.</summary>
    function ItemAt(AIndex: Integer): TPersistent; virtual;
    /// <summary>목록에 보일 글자.</summary>
    function ItemText(AIndex: Integer): string; virtual;
    /// <summary>새 항목을 끝에 만든다. 돌려주는 값은 그 위치(실패하면 예외).</summary>
    function AddItem: Integer; virtual;
    /// <summary>AIndex 번째 항목을 없앤다(중첩 인스펙터는 이미 떼어 놓았다).</summary>
    procedure DeleteItem(AIndex: Integer); virtual;
    /// <summary>AIndex 번째 항목을 ANewIndex 로 옮긴다.</summary>
    procedure MoveItem(AIndex, ANewIndex: Integer); virtual;
    /// <summary>항목 추가·삭제·이동이나 값 변경이 있었는가.</summary>
    property Modified: Boolean read FModified;
  public
    /// <summary>
    ///   항목 추가·삭제·이동이나 값 변경이 있을 때마다 — 모달이 아니게(Show) 띄운 호스트(IDE 의 메뉴 디자이너)가
    ///   바뀔 때마다 설계를 고쳐졌다고 알린다(닫을 때 한 번이 아니라).
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property InspectedItem: TObject read FInspectedItem;
    property OnInspectItem: TProc<TObject> read FOnInspectItem write FOnInspectItem;
    procedure RefreshEditedItem;
    /// <summary>
    ///   새로 여는 컬렉션 다이얼로그마다 중첩 인스펙터(실제 타입 TObjectInspector)를 받아 꾸미는 훅 — 호스트(IDE)가
    ///   이벤트 칸의 두 번 누르기·편집기를 건다. 항목의 하위 컬렉션을 열 때 생기는 다이얼로그에도 걸린다.
    ///   주의: 전역이다 — 건 쪽이 다이얼로그를 닫은 뒤 nil 로 되돌린다.
    /// </summary>
    class var OnConfigure: TProc<TComponent>;
    /// <summary>컬렉션 편집 다이얼로그를 만든다. ACollection 은 참조만 보관한다.</summary>
    constructor CreateFor(ACollection: TCollection; AUseEmbeddedInspector: Boolean = True); reintroduce;
    /// <summary>ACollection 에 맞는 편집 다이얼로그 — 트리 노드는 트리 편집기, 그 밖은 목록 편집기.</summary>
    class function NewFor(ACollection: TCollection; AUseEmbeddedInspector: Boolean = True): TInspectorCollectionDialog;

    /// <summary>
    ///   컬렉션 편집 다이얼로그를 띄웁니다. 편집은 대상 컬렉션에 즉시(live) 반영되므로 취소가
    ///   없습니다 — 승인 콜백(ACanApply)은 다이얼로그를 열기 전에 한 번 호출하며, 거부되면
    ///   다이얼로그를 아예 열지 않고 False 를 반환합니다.
    ///   항목 추가/삭제/순서변경 또는 중첩 인스펙터의 값 변경이 한 번이라도 있었으면 True 를
    ///   반환합니다(호출자는 이때 인스펙터 트리를 갱신하면 됩니다).
    /// </summary>
    /// <param name="ACollection">편집 대상 컬렉션(입력·출력). nil 이면 아무 일도 하지 않습니다.</param>
    /// <param name="ACanApply">열기 전 승인 콜백(nil 허용). False 를 반환하면 열지 않습니다.</param>
    /// <returns>편집으로 컬렉션이 실제로 바뀌었으면 True</returns>
    class function Execute(ACollection: TCollection; const ACanApply: TInspectorApplyCheck = nil): Boolean;
  end;

  /// <summary>
  ///   트리 노드(TTreeNodes) 편집기 — Delphi 의 TreeView Items Editor 상당. 왼쪽에 트리를 그대로 보여 주고
  ///   추가·하위 추가·삭제·위아래 이동, 끌어서 순서와 부모 바꾸기, F2 로 글자 고치기를 하며, 오른쪽 인스펙터가
  ///   고른 노드를 편집한다. 컬렉션 편집기처럼 대상에 바로 반영한다.
  /// </summary>
  TInspectorTreeNodesDialog = class(TInspectorCollectionDialog)
  private
    FBtnAddChild: TButton;
    FCurrent: TTreeNode;
    FTree: TTreeView;
    FRoot: TTreeNodes;

    procedure AddChildClick(ASender: TObject);
    procedure AddTo(ANodes: TTreeNodes);
    procedure FillTree(AFrom, ATo: TTreeNodes);
    function  FindShown(ANodes: TTreeNodes; ANode: TTreeNode): TTreeNode;
    procedure TreeNodeEdited(ANode: TTreeNode);
    procedure TreeNodeMoved(ANode: TTreeNode);
    procedure TreeNodeSelected(ANode: TTreeNode);
  protected
    procedure CreateControls; override;
    procedure DoAdd; override;
    procedure DoDelete; override;
    procedure DoMove(ADelta: Integer); override;
    procedure RebuildList(ASelectIndex: Integer); override;
    procedure UpdateButtons; override;
  public
    /// <summary>고른 노드 아래에 노드를 만든다(고른 것이 없으면 최상위).</summary>
    procedure AddChild;
    /// <summary>ANode(대상 트리의 노드)를 고른다.</summary>
    procedure Choose(ANode: TTreeNode);
    /// <summary>화면의 트리 — 그 노드의 Data 가 대상 노드다.</summary>
    property Tree: TTreeView read FTree;
    /// <summary>지금 고른 대상 노드(없으면 nil).</summary>
    property Current: TTreeNode read FCurrent;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Winapi.Windows,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Dialogs,
  System.Lang,
  System.Log,
  Vcl.Themes,
  Vcl.Inspector,
  Vcl.ControlEvents;   // 주의: implementation 전용 — 중첩 인스펙터(순환 참조 방지)
{$ENDREGION}

const
  // 96DPI 기준 논리값 — 폼/패널은 VCL 스케일링(Scaled)이 처리한다.
  BTN_HEIGHT   = 28;
  BTN_WIDTH    = 80;
  FOOTER_HEIGHT = 48;
  PAD          = 12;

  { Vcl.Base.Graphics.TPicture 가 읽는 파일 }
  FILE_PICTURE_MASKS = '*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.ico;*.tif;*.tiff;*.webp;*.svg';

  // 컬렉션 다이얼로그 전용 메트릭(96DPI 기준)
  LIST_WIDTH    = 240;
  TOOLBAR_HEIGHT = 36;
  TOOL_BTN_WIDTH = 54;
  TREE_BTN_WIDTH = 42;
  TOOL_BTN_HEIGHT = 26;

  // 컬렉션 다이얼로그 버튼 Tag — DoBtnClick 분기 전용. 이름 있는 상수로 매직넘버를 없애고,
  // 여기 없는 Tag(툴바에 새 버튼을 추가하며 지정을 빠뜨린 경우)는 DoBtnClick 에서 아무 동작도
  // 하지 않는다(else 를 "닫기"로 두면 조용히 다이얼로그가 닫힌다).
  TAG_BTN_CLOSE  = 0;
  TAG_BTN_ADD    = 2;
  TAG_BTN_DELETE = 3;
  TAG_BTN_UP     = 4;
  TAG_BTN_DOWN   = 5;

/// <summary>
///   대상 그래픽을 비웁니다. TPersistent.Assign(nil) 의 기본 구현은 EConvertError 를 던지므로
///   (TBitmap/TIcon/TPngImage 는 처리하지만 커스텀 TGraphic 은 그렇지 않다) 같은 클래스의 빈
///   인스턴스를 대입하는 방식으로 지웁니다. 그래도 실패하면 예외가 호출자로 전파됩니다
///   (호출자가 로깅 후 False 로 처리).
/// </summary>
procedure ClearGraphic(AGraphic: TGraphic);
begin
  var LEmpty := TGraphicClass(AGraphic.ClassType).Create;   // TGraphic.Create 는 virtual
  try
    AGraphic.Assign(LEmpty);
  finally
    LEmpty.Free;
  end;
end;

{$REGION 'TInspectorStringsDialog'}
procedure TInspectorStringsDialog.InitializeNewForm;
begin
  inherited;

  Width := 520;
  Height := 420;
  ContentPadding := 0;
end;

constructor TInspectorStringsDialog.CreateFor(AStrings: TStrings);
begin
  inherited CreateNew(Application);

  FStrings := AStrings;

  Caption := SRes(@SInspectorStringsTitle);
  SetTitle(SRes(@SInspectorStringsTitle));
  ApplyFormTheme;
end;

procedure TInspectorStringsDialog.CreateControls;
begin
  { 푸터 — 먼저 만들어 하단을 차지하게 한다 }
  FPanelFooter := TPanel.Create(Self);
  FPanelFooter.Parent := ContentPanel;   // 주의: Parent 를 가장 먼저(핸들 확보) — CLAUDE.md
  FPanelFooter.Align := alBottom;
  FPanelFooter.Height := Sc(FOOTER_HEIGHT);
  FPanelFooter.Color := Theme('bg.secondary');

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := FPanelFooter;
  FBtnCancel.Caption := SLang('btn.cancel');
  FBtnCancel.SetBounds(FPanelFooter.Width - Sc(BTN_WIDTH + PAD), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnCancel.Anchors := [akTop, akRight];
  FBtnCancel.Tag := 0;
  FBtnCancel.TabStop := True;
  FBtnCancel.TabOrder := 2;
  FBtnCancel.OnClick := DoBtnClick;

  FBtnOK := TButton.Create(Self);
  FBtnOK.Parent := FPanelFooter;
  FBtnOK.Caption := SLang('btn.ok');
  FBtnOK.SetBounds(FPanelFooter.Width - Sc(BTN_WIDTH * 2 + PAD * 2), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnOK.Anchors := [akTop, akRight];
  FBtnOK.Tag := 1;
  FBtnOK.TabStop := True;
  FBtnOK.TabOrder := 1;
  FBtnOK.Default := True;
  FBtnOK.OnClick := DoBtnClick;

  { 바디 }
  FPanelBody := TPanel.Create(Self);
  FPanelBody.Parent := ContentPanel;
  FPanelBody.Align := alClient;
  FPanelBody.Color := Theme('bg');

  FMemo := TMemo.Create(Self);
  FMemo.Parent := FPanelBody;
  FMemo.AlignWithMargins := True;
  FMemo.Margins.SetBounds(Sc(PAD), Sc(PAD), Sc(PAD), Sc(PAD));
  FMemo.Align := alClient;
  FMemo.TabStop := True;
  FMemo.TabOrder := 0;
  if Assigned(FStrings) then
  begin
    FMemo.Lines.Assign(FStrings);
  end;
  { the keys go to the text from the start }
  ActiveSCControl := FMemo;
end;

procedure TInspectorStringsDialog.DoBtnClick(ASender: TObject);
begin
  if TButton(ASender).Tag = 1 then
  begin
    ModalResult := mrOk;
  end
  else
  begin
    ModalResult := mrCancel;
  end;
end;

class function TInspectorStringsDialog.Execute(AStrings: TStrings;
  const ACanApply: TInspectorApplyCheck): Boolean;
begin
  Result := False;
  if not Assigned(AStrings) then
  begin
    Exit;
  end;

  var LDialog := TInspectorStringsDialog.CreateFor(AStrings);
  try
    if LDialog.ShowModal <> mrOk then
    begin
      Exit;
    end;

    // 되쓰기 직전 승인(veto) — 거부되면 대상에 손대지 않는다.
    if Assigned(ACanApply) and (not ACanApply()) then
    begin
      Exit;
    end;

    try
      AStrings.Assign(LDialog.FMemo.Lines);
      Result := True;
    except
      on E: Exception do
      begin
        // 대상이 되쓰기를 거부할 수 있다(읽기 전용 목록 등). 에디터 계약상 예외를 밖으로 던지지 않는다.
        TLog.Instance.Error(Format('문자열 되쓰기 실패 (%s: %s)', [E.ClassName, E.Message]), 'Inspector');
        Result := False;
      end;
    end;
  finally
    LDialog.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TInspectorGraphicDialog'}
destructor TInspectorGraphicDialog.Destroy;
begin
  FreeAndNil(FPicture);
  FreeAndNil(FFilePicture);
  inherited;
end;

procedure TInspectorGraphicDialog.InitializeNewForm;
begin
  inherited;

  Width := 560;
  Height := 460;
  ContentPadding := 0;

  FPicture := TPicture.Create;
end;

constructor TInspectorGraphicDialog.CreateFor(AGraphic: TGraphic);
begin
  inherited CreateNew(Application);

  FGraphic := AGraphic;

  Caption := SRes(@SInspectorGraphicTitle);
  SetTitle(SRes(@SInspectorGraphicTitle));
  ApplyFormTheme;
end;

constructor TInspectorGraphicDialog.CreateFor(APicture: Vcl.Base.Graphics.TPicture);
begin
  inherited CreateNew(Application);

  FFilePicture := Vcl.Base.Graphics.TPicture.Create;
  FFilePicture.Assign(APicture);

  Caption := SRes(@SInspectorGraphicTitle);
  SetTitle(SRes(@SInspectorGraphicTitle));
  ApplyFormTheme;
end;

procedure TInspectorGraphicDialog.CreateControls;
begin
  { 푸터 — 좌측은 불러오기/저장/지우기, 우측은 확인/취소 }
  FPanelFooter := TPanel.Create(Self);
  FPanelFooter.Parent := ContentPanel;   // 주의: Parent 를 가장 먼저(핸들 확보) — CLAUDE.md
  FPanelFooter.Align := alBottom;
  FPanelFooter.Height := Sc(FOOTER_HEIGHT);
  FPanelFooter.Color := Theme('bg.secondary');

  FBtnLoad := TButton.Create(Self);
  FBtnLoad.Parent := FPanelFooter;
  FBtnLoad.Caption := SRes(@SInspectorGraphicLoad);
  FBtnLoad.SetBounds(Sc(PAD), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnLoad.Tag := 2;
  FBtnLoad.TabStop := True;
  FBtnLoad.TabOrder := 1;
  FBtnLoad.OnClick := DoBtnClick;

  FBtnSave := TButton.Create(Self);
  FBtnSave.Parent := FPanelFooter;
  FBtnSave.Caption := SRes(@SInspectorGraphicSave);
  FBtnSave.SetBounds(Sc(PAD * 2 + BTN_WIDTH), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnSave.Tag := 3;
  FBtnSave.TabStop := True;
  FBtnSave.TabOrder := 2;
  FBtnSave.OnClick := DoBtnClick;

  FBtnClear := TButton.Create(Self);
  FBtnClear.Parent := FPanelFooter;
  FBtnClear.Caption := SRes(@SInspectorGraphicClear);
  FBtnClear.SetBounds(Sc(PAD * 3 + BTN_WIDTH * 2), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnClear.Tag := 4;
  FBtnClear.TabStop := True;
  FBtnClear.TabOrder := 3;
  FBtnClear.OnClick := DoBtnClick;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := FPanelFooter;
  FBtnCancel.Caption := SLang('btn.cancel');
  FBtnCancel.SetBounds(FPanelFooter.Width - Sc(BTN_WIDTH + PAD), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnCancel.Anchors := [akTop, akRight];
  FBtnCancel.Tag := 0;
  FBtnCancel.TabStop := True;
  FBtnCancel.TabOrder := 5;
  FBtnCancel.OnClick := DoBtnClick;

  FBtnOK := TButton.Create(Self);
  FBtnOK.Parent := FPanelFooter;
  FBtnOK.Caption := SLang('btn.ok');
  FBtnOK.SetBounds(FPanelFooter.Width - Sc(BTN_WIDTH * 2 + PAD * 2), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnOK.Anchors := [akTop, akRight];
  FBtnOK.Tag := 1;
  FBtnOK.TabStop := True;
  FBtnOK.TabOrder := 4;
  FBtnOK.Default := True;
  FBtnOK.OnClick := DoBtnClick;

  { 바디 — 미리보기 }
  FPanelBody := TPanel.Create(Self);
  FPanelBody.Parent := ContentPanel;
  FPanelBody.Align := alClient;
  FPanelBody.Color := Theme('bg');

  // 주의: TImageBox(Vcl.ImageBox) 대신 WIC 로 그린다 — 그쪽은 lumiimage.dll(8.8MB)로 디코딩해, 인스펙터를 쓰는
  //   앱이 그림 미리보기 하나 때문에 그 DLL 을 안고 갔다.
  if Assigned(FFilePicture) then
  begin
    FFileView := Vcl.Base.StdCtrls.TImage.Create(Self);
    FFileView.Parent := FPanelBody;
    FFileView.Align := Vcl.Base.Controls.TAlign.alClient;
    UpdatePreview;
    Exit;
  end;

  FImage := TWicImageView.Create(Self);
  FImage.Parent := FPanelBody;
  FImage.AlignWithMargins := True;
  FImage.Margins.SetBounds(Sc(PAD), Sc(PAD), Sc(PAD), Sc(PAD));
  FImage.Align := alClient;

  if Assigned(FGraphic) and (not FGraphic.Empty) then
  begin
    try
      FPicture.Assign(FGraphic);
    except
      on E: Exception do
      begin
        TLog.Instance.Warn(Format('그래픽 복사 실패 (%s: %s)', [E.ClassName, E.Message]), 'Inspector');
      end;
    end;
  end;

  UpdatePreview;
end;

procedure TInspectorGraphicDialog.DoBtnClick(ASender: TObject);
begin
  case TButton(ASender).Tag of
    1:
      begin
        ModalResult := mrOk;
      end;
    2:
      begin
        DoLoad;
      end;
    3:
      begin
        DoSave;
      end;
    4:
      begin
        DoClear;
      end;
  else
    begin
      ModalResult := mrCancel;
    end;
  end;
end;

procedure TInspectorGraphicDialog.DoClear;
begin
  if Assigned(FFilePicture) then
    FFilePicture.Clear
  else
    FPicture.Graphic := nil;
  UpdatePreview;
end;

procedure TInspectorGraphicDialog.LoadFilePicture(const AFileName: string);
begin
  { 읽을 수 없는 파일이면 앞의 그림을 그대로 둔다 }
  var LLoaded := Vcl.Base.Graphics.TPicture.Create;
  try
    LLoaded.LoadFromFile(AFileName);
    if LLoaded.Readable then
      FFilePicture.Assign(LLoaded);
  finally
    LLoaded.Free;
  end;
end;

procedure TInspectorGraphicDialog.DoLoad;
begin
  var LDialog := TOpenDialog.Create(nil);
  try
    LDialog.Filter := if Assigned(FFilePicture) then FILE_PICTURE_MASKS + '|' + FILE_PICTURE_MASKS else GraphicFilter(TGraphic);
    LDialog.Options := LDialog.Options + [ofFileMustExist];
    if not LDialog.Execute(Handle) then
    begin
      Exit;
    end;

    try
      if Assigned(FFilePicture) then
        LoadFilePicture(LDialog.FileName)
      else
        FPicture.LoadFromFile(LDialog.FileName);
    except
      on E: Exception do
      begin
        // 지원하지 않는 포맷·손상 파일 — 다이얼로그를 닫지 않고 기존 이미지를 유지한다.
        TLog.Instance.Error(Format('이미지 불러오기 실패: %s (%s: %s)',
          [LDialog.FileName, E.ClassName, E.Message]), 'Inspector');
      end;
    end;

    UpdatePreview;
  finally
    LDialog.Free;
  end;
end;

procedure TInspectorGraphicDialog.DoSave;
begin
  if Assigned(FFilePicture) then
  begin
    SaveFilePicture;
    Exit;
  end;

  if not Assigned(FPicture.Graphic) then
  begin
    Exit;
  end;

  var LDialog := TSaveDialog.Create(nil);
  try
    LDialog.Filter := GraphicFilter(TGraphic);
    LDialog.DefaultExt := GraphicExtension(TGraphicClass(FPicture.Graphic.ClassType));
    LDialog.Options := LDialog.Options + [ofOverwritePrompt];
    if not LDialog.Execute(Handle) then
    begin
      Exit;
    end;

    try
      FPicture.SaveToFile(LDialog.FileName);
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('이미지 저장 실패: %s (%s: %s)',
          [LDialog.FileName, E.ClassName, E.Message]), 'Inspector');
      end;
    end;
  finally
    LDialog.Free;
  end;
end;

{ 파일의 바이트를 그대로 — 형식은 처음 파일의 것이다 }
procedure TInspectorGraphicDialog.SaveFilePicture;
begin
  if Length(FFilePicture.Data) = 0 then
  begin
    Exit;
  end;

  var LDialog := TSaveDialog.Create(nil);
  try
    var LExtension := ExtractFileExt(FFilePicture.SourceName);
    if LExtension <> '' then
    begin
      LDialog.Filter := '*' + LExtension + '|*' + LExtension;
      LDialog.DefaultExt := Copy(LExtension, 2, MaxInt);
    end;
    LDialog.Options := LDialog.Options + [ofOverwritePrompt];
    if not LDialog.Execute(Handle) then
    begin
      Exit;
    end;

    try
      TFile.WriteAllBytes(LDialog.FileName, FFilePicture.Data);
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('이미지 저장 실패: %s (%s: %s)',
          [LDialog.FileName, E.ClassName, E.Message]), 'Inspector');
      end;
    end;
  finally
    LDialog.Free;
  end;
end;

procedure TInspectorGraphicDialog.UpdatePreview;
begin
  if Assigned(FFileView) then
  begin
    FFileView.Picture := FFilePicture;
    Exit;
  end;

  if (not Assigned(FPicture.Graphic)) or FPicture.Graphic.Empty then
  begin
    FImage.LoadFromBytes(nil);
    Exit;
  end;

  // 그래픽을 원래 포맷 그대로 스트림에 써서 WIC 로 디코딩한다(BMP/PNG/JPEG/ICO…). 읽지 못하면 빈 미리보기.
  var LStream := TMemoryStream.Create;
  try
    try
      FPicture.Graphic.SaveToStream(LStream);
      LStream.Position := 0;
      FImage.LoadFromStream(LStream);
    except
      on E: Exception do
      begin
        TLog.Instance.Warn(Format('미리보기 생성 실패 (%s: %s)', [E.ClassName, E.Message]), 'Inspector');
        FImage.LoadFromBytes(nil);
      end;
    end;
  finally
    LStream.Free;
  end;
end;

class function TInspectorGraphicDialog.Execute(APicture: Vcl.Base.Graphics.TPicture;
  const ACanApply: TInspectorApplyCheck): Boolean;
begin
  Result := False;
  if not Assigned(APicture) then
  begin
    Exit;
  end;

  var LDialog := TInspectorGraphicDialog.CreateFor(APicture);
  try
    if LDialog.ShowModal <> mrOk then
    begin
      Exit;
    end;

    // 되쓰기 직전 승인(veto) — 거부되면 대상에 손대지 않는다.
    if Assigned(ACanApply) and (not ACanApply()) then
    begin
      Exit;
    end;

    APicture.Assign(LDialog.FFilePicture);
    Result := True;
  finally
    LDialog.Free;
  end;
end;

class function TInspectorGraphicDialog.Execute(AGraphic: TGraphic;
  const ACanApply: TInspectorApplyCheck): Boolean;
begin
  Result := False;
  if not Assigned(AGraphic) then
  begin
    Exit;
  end;

  var LDialog := TInspectorGraphicDialog.CreateFor(AGraphic);
  try
    if LDialog.ShowModal <> mrOk then
    begin
      Exit;
    end;

    // 되쓰기 직전 승인(veto) — 거부되면 대상에 손대지 않는다.
    if Assigned(ACanApply) and (not ACanApply()) then
    begin
      Exit;
    end;

    try
      if Assigned(LDialog.FPicture.Graphic) then
      begin
        AGraphic.Assign(LDialog.FPicture.Graphic);
      end
      else
      begin
        ClearGraphic(AGraphic);   // 지우기 — Assign(nil) 은 EConvertError 가 날 수 있다
      end;

      Result := True;
    except
      on E: Exception do
      begin
        // 포맷 변환 불가(예: PNG → TIcon)·지우기 불가 등. 에디터 계약상 예외를 밖으로 던지지 않는다.
        TLog.Instance.Error(Format('그래픽 되쓰기 실패 (%s: %s)', [E.ClassName, E.Message]), 'Inspector');
        Result := False;
      end;
    end;
  finally
    LDialog.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TInspectorCollectionDialog'}
procedure TInspectorCollectionDialog.InitializeNewForm;
begin
  inherited;

  Width := if FUseEmbeddedInspector then 720 else 420;
  Height := 480;
  ContentPadding := 0;
end;

class function TInspectorCollectionDialog.NewFor(ACollection: TCollection; AUseEmbeddedInspector: Boolean): TInspectorCollectionDialog;
begin
  if ACollection is TTreeNodes then
  begin
    Result := TInspectorTreeNodesDialog.CreateFor(ACollection, AUseEmbeddedInspector);
    Result.Caption := SRes(@SInspectorTreeTitle);
    Result.SetTitle(SRes(@SInspectorTreeTitle));
  end
  else
  begin
    Result := TInspectorCollectionDialog.CreateFor(ACollection, AUseEmbeddedInspector);
  end;
end;

constructor TInspectorCollectionDialog.CreateFor(ACollection: TCollection; AUseEmbeddedInspector: Boolean);
begin
  FUseEmbeddedInspector := AUseEmbeddedInspector;
  inherited CreateNew(Application);

  FCollection := ACollection;

  Caption := SRes(@SInspectorCollectionTitle);
  SetTitle(SRes(@SInspectorCollectionTitle));
  ApplyFormTheme;
end;

procedure TInspectorCollectionDialog.CreateControls;
begin
  { 푸터 — 먼저 만들어 하단을 차지하게 한다 }
  FPanelFooter := TPanel.Create(Self);
  FPanelFooter.Parent := ContentPanel;   // 주의: Parent 를 가장 먼저(핸들 확보) — CLAUDE.md
  FPanelFooter.Align := alBottom;
  FPanelFooter.Height := Sc(FOOTER_HEIGHT);
  FPanelFooter.Color := Theme('bg.secondary');

  FBtnClose := TButton.Create(Self);
  FBtnClose.Parent := FPanelFooter;
  FBtnClose.Caption := SLang('btn.close');
  FBtnClose.SetBounds(FPanelFooter.Width - Sc(BTN_WIDTH + PAD), Sc(10), Sc(BTN_WIDTH), Sc(BTN_HEIGHT));
  FBtnClose.Anchors := [akTop, akRight];
  FBtnClose.Tag := TAG_BTN_CLOSE;
  FBtnClose.TabStop := True;
  FBtnClose.TabOrder := 5;
  FBtnClose.OnClick := DoBtnClick;

  { 바디 }
  FPanelBody := TPanel.Create(Self);
  FPanelBody.Parent := ContentPanel;
  FPanelBody.Align := alClient;
  FPanelBody.Color := Theme('bg');

  { 좌측 — 항목 목록 + 도구 버튼 }
  FPanelLeft := TPanel.Create(Self);
  FPanelLeft.Parent := FPanelBody;
  FPanelLeft.Align := alLeft;
  FPanelLeft.Width := Sc(LIST_WIDTH);
  FPanelLeft.Color := Theme('bg');

  FPanelButtons := TPanel.Create(Self);
  FPanelButtons.Parent := FPanelLeft;   // 도구 버튼 밴드를 먼저(alBottom) → 목록이 남은 영역을 먹는다
  FPanelButtons.Align := alBottom;
  FPanelButtons.Height := Sc(TOOLBAR_HEIGHT);
  FPanelButtons.Color := Theme('bg');

  FBtnAdd := TButton.Create(Self);
  FBtnAdd.Parent := FPanelButtons;
  { 아이콘 단추 + 힌트 — 목록 폭에 글자 단추 넷은 들어가지 않는다(델파이 컬렉션 편집기도 아이콘) }
  FBtnAdd.IconName := 'add';
  FBtnAdd.Hint := SRes(@SInspectorCollectionAdd);
  FBtnAdd.ShowHint := True;
  FBtnAdd.SetBounds(Sc(PAD), Sc(4), Sc(TOOL_BTN_WIDTH), Sc(TOOL_BTN_HEIGHT));
  FBtnAdd.Tag := TAG_BTN_ADD;
  FBtnAdd.TabStop := True;
  FBtnAdd.TabOrder := 1;
  FBtnAdd.OnClick := DoBtnClick;

  FBtnDelete := TButton.Create(Self);
  FBtnDelete.Parent := FPanelButtons;
  FBtnDelete.IconName := 'trash';
  FBtnDelete.Hint := SRes(@SInspectorCollectionDelete);
  FBtnDelete.ShowHint := True;
  FBtnDelete.SetBounds(Sc(PAD + (TOOL_BTN_WIDTH + 4)), Sc(4), Sc(TOOL_BTN_WIDTH), Sc(TOOL_BTN_HEIGHT));
  FBtnDelete.Tag := TAG_BTN_DELETE;
  FBtnDelete.TabStop := True;
  FBtnDelete.TabOrder := 2;
  FBtnDelete.OnClick := DoBtnClick;

  FBtnUp := TButton.Create(Self);
  FBtnUp.Parent := FPanelButtons;
  FBtnUp.IconName := 'arrow-up';
  FBtnUp.Hint := SRes(@SInspectorCollectionUp);
  FBtnUp.ShowHint := True;
  FBtnUp.SetBounds(Sc(PAD + (TOOL_BTN_WIDTH + 4) * 2), Sc(4), Sc(TOOL_BTN_WIDTH), Sc(TOOL_BTN_HEIGHT));
  FBtnUp.Tag := TAG_BTN_UP;
  FBtnUp.TabStop := True;
  FBtnUp.TabOrder := 3;
  FBtnUp.OnClick := DoBtnClick;

  FBtnDown := TButton.Create(Self);
  FBtnDown.Parent := FPanelButtons;
  FBtnDown.IconName := 'arrow-down';
  FBtnDown.Hint := SRes(@SInspectorCollectionDown);
  FBtnDown.ShowHint := True;
  FBtnDown.SetBounds(Sc(PAD + (TOOL_BTN_WIDTH + 4) * 3), Sc(4), Sc(TOOL_BTN_WIDTH), Sc(TOOL_BTN_HEIGHT));
  FBtnDown.Tag := TAG_BTN_DOWN;
  FBtnDown.TabStop := True;
  FBtnDown.TabOrder := 4;
  FBtnDown.OnClick := DoBtnClick;

  FList := TListBox.Create(Self);
  FList.Parent := FPanelLeft;
  FList.AlignWithMargins := True;
  FList.Margins.SetBounds(Sc(PAD), Sc(PAD), 0, 0);
  FList.Align := alClient;
  FList.TabStop := True;
  FList.TabOrder := 0;
  FList.OnSelect := MapEvent(FList,
    procedure(ASender: TObject; AIndex: Integer)
    begin
      SetInspectorTarget(AIndex);
      UpdateButtons;
    end);
  // 주의: TListBox.KeyDown 은 화살표(VK_UP/VK_DOWN 등) 이동 시 FSelectedIndex 만 바꾸고
  //   OnSelect 를 발화하지 않는다(마우스 클릭·VK_RETURN 경로에서만 발화) — 공용 컨트롤이라
  //   여기서 발화 여부를 바꾸면 다른 소비자(Vcl.ComboBox/Vcl.Bar/Vcl.DataControls 등, OnSelect 에서
  //   팝업 닫기·DB 기록 등을 수행)가 키 반복마다 그 동작을 타는 회귀가 생긴다. 따라서 베이스는
  //   그대로 두고, 이 다이얼로그에서만 OnKeyUp 후처리로 중첩 인스펙터/버튼 상태를 동기화한다.
  FList.OnKeyUp := DoListKeyUp;

  { 우측 — 중첩 인스펙터 }
  if FUseEmbeddedInspector then
  begin
    var LInspector := TObjectInspector.Create(Self);
    LInspector.Parent := FPanelBody;
    LInspector.AlignWithMargins := True;
    LInspector.Margins.SetBounds(Sc(PAD), Sc(PAD), Sc(PAD), Sc(PAD));
    LInspector.Align := alClient;
    LInspector.TabStop := True;
    LInspector.TabOrder := 1;
    // 주의: veto 훅이지만 여기서는 거부하지 않는다(항상 True) — 값이 바뀌었음을 알고 목록 캡션을
    //   갱신하기 위한 통지 용도로만 쓴다.
    LInspector.OnItemSetValue := InspectorSetValue;
    FInspector := LInspector;
    if Assigned(OnConfigure) then
    begin
      OnConfigure(LInspector);
    end;
  end
  else
    FPanelLeft.Align := alClient;

  RebuildList(0);
end;

procedure TInspectorCollectionDialog.Changed;
begin
  FModified := True;
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TInspectorCollectionDialog.CMRefreshItems(var AMessage: TMessage);
begin
  // 중첩 인스펙터가 값을 기록한 뒤 도착한다 — 이제 DisplayName 이 새 값을 반영한다.
  Changed;
  RebuildList(FList.SelectedIndex);
end;

procedure TInspectorCollectionDialog.DoAdd;
begin
  var LNewIndex := -1;
  try
    LNewIndex := AddItem;
  except
    on E: Exception do
    begin
      // 항목 생성이 대상 컴포넌트에서 거부될 수 있다(최대 개수 제한 등). 예외를 밖으로 던지지 않는다.
      TLog.Instance.Error(Format('컬렉션 항목 추가 실패 (%s: %s)', [E.ClassName, E.Message]), 'Inspector');
      Exit;
    end;
  end;

  if LNewIndex < 0 then
  begin
    Exit;
  end;

  Changed;
  RebuildList(LNewIndex);
end;

procedure TInspectorCollectionDialog.DoBtnClick(ASender: TObject);
begin
  // 주의: 알 수 없는 Tag(툴바에 새 버튼을 추가하며 Tag 지정을 빠뜨린 경우)는 아무 case 에도 걸리지
  //   않아 아무 동작도 하지 않는다 — else 를 "닫기" 로 두면 조용히 다이얼로그가 닫힌다.
  case TButton(ASender).Tag of
    TAG_BTN_ADD:
      begin
        DoAdd;
      end;
    TAG_BTN_DELETE:
      begin
        DoDelete;
      end;
    TAG_BTN_UP:
      begin
        DoMove(-1);
      end;
    TAG_BTN_DOWN:
      begin
        DoMove(1);
      end;
    TAG_BTN_CLOSE:
      begin
        // 닫기 — 편집은 이미 live 반영됐다(취소 없음). 모달이 아니게 띄웠으면 창을 닫는다.
        if fsModal in FormState then
        begin
          ModalResult := mrOk;
        end
        else
        begin
          Close;
        end;
      end;
  end;
end;

procedure TInspectorCollectionDialog.DoDelete;
begin
  var LIndex := SelectedIndex;
  if LIndex < 0 then
  begin
    Exit;
  end;

  // 주의: UAF 방지 — 곧 해제될 항목을 중첩 인스펙터가 붙들고 있으면 dangling 이 된다.
  //   반드시 Free 보다 먼저 떼어낸다.
  SetInspectorTarget(-1);

  try
    DeleteItem(LIndex);
  except
    on E: Exception do
    begin
      TLog.Instance.Error(Format('컬렉션 항목 삭제 실패 (%s: %s)', [E.ClassName, E.Message]), 'Inspector');
    end;
  end;

  Changed;
  RebuildList(LIndex);
end;

procedure TInspectorCollectionDialog.DoListKeyUp(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  // 화살표/Home/End 로 목록 선택이 바뀐 뒤(KeyDown 은 이미 처리 완료) 중첩 인스펙터 타깃과
  // 버튼 상태를 현재 SelectedIndex 에 맞춰 동기화한다. 그렇지 않으면 인스펙터가 옛 항목을 계속
  // 보여주는 상태에서 삭제를 누를 때 화면과 다른 항목이 지워진다.
  case AKey of
    VK_UP, VK_DOWN, VK_HOME, VK_END:
      begin
        SetInspectorTarget(FList.SelectedIndex);
        UpdateButtons;
      end;
  end;
end;

procedure TInspectorCollectionDialog.DoMove(ADelta: Integer);
begin
  var LIndex := SelectedIndex;
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LNewIndex := LIndex + ADelta;
  if (LNewIndex < 0) or (LNewIndex >= ItemCount) then
  begin
    Exit;
  end;

  try
    MoveItem(LIndex, LNewIndex);   // 순서 변경 — 항목 객체는 그대로다(해제되지 않는다)
  except
    on E: Exception do
    begin
      TLog.Instance.Error(Format('컬렉션 항목 이동 실패 (%s: %s)', [E.ClassName, E.Message]), 'Inspector');
      Exit;
    end;
  end;

  Changed;
  RebuildList(LNewIndex);
end;

function TInspectorCollectionDialog.InspectorSetValue(ASender: TObject; AItem: TInspectorItem;
  var AValue: TValue): Boolean;
begin
  Result := True;   // 주의: veto 훅이다 — 값 설정을 막지 않도록 반드시 True 를 반환한다.
  // 주의: 아직 기록 전이다 — OnChange(호스트가 설계 상태를 찍는다)는 기록 뒤 CMRefreshItems 에서 부른다.
  FModified := True;

  // DisplayName 은 값이 기록된 "뒤" 에야 바뀐다. 여기서 목록을 갱신하면 옛 이름을 읽으므로
  // 자가 메시지를 던져 기록 완료 후에 갱신한다(폼이 닫히면 메시지도 함께 사라져 안전하다).
  if HandleAllocated then
  begin
    PostMessage(Handle, CM_INSPECTOR_COLLECTION_REFRESH, 0, 0);
  end;
end;

procedure TInspectorCollectionDialog.RebuildList(ASelectIndex: Integer);
begin
  FList.Clear;
  for var I := 0 to ItemCount - 1 do
  begin
    FList.Add(ItemText(I));
  end;

  var LIndex := ASelectIndex;
  if LIndex >= FList.Items.Count then
  begin
    LIndex := FList.Items.Count - 1;
  end;

  if (LIndex < 0) and (FList.Items.Count > 0) then
  begin
    LIndex := 0;
  end;

  FList.SelectedIndex := LIndex;   // 필드 직접 대입 — OnSelect 는 발화하지 않는다(재진입 없음)
  FList.EnsureItemVisible(LIndex);   // 추가/삭제/이동 후 새로 선택된 항목이 화면 밖에 남지 않도록 스크롤
  FList.Invalidate;

  SetInspectorTarget(LIndex);
  UpdateButtons;
end;

function TInspectorCollectionDialog.SelectedIndex: Integer;
begin
  Result := FList.SelectedIndex;
  if (Result < 0) or (Result >= ItemCount) then
  begin
    Result := -1;
  end;
end;

function TInspectorCollectionDialog.ItemCount: Integer;
begin
  Result := 0;
  if Assigned(FCollection) then
  begin
    Result := FCollection.Count;
  end;
end;

function TInspectorCollectionDialog.ItemAt(AIndex: Integer): TPersistent;
begin
  Result := FCollection.Items[AIndex];
end;

function TInspectorCollectionDialog.ItemText(AIndex: Integer): string;
begin
  Result := Format('%d - %s', [AIndex, FCollection.Items[AIndex].DisplayName]);
end;

function TInspectorCollectionDialog.AddItem: Integer;
begin
  Result := -1;
  if Assigned(FCollection) then
  begin
    Result := FCollection.Add.Index;
  end;
end;

procedure TInspectorCollectionDialog.DeleteItem(AIndex: Integer);
begin
  FCollection.Items[AIndex].Free;   // TCollectionItem.Free 가 컬렉션에서 자신을 제거한다(별도 Remove 불필요)
end;

procedure TInspectorCollectionDialog.MoveItem(AIndex, ANewIndex: Integer);
begin
  FCollection.Items[AIndex].Index := ANewIndex;
end;

procedure TInspectorCollectionDialog.RefreshEditedItem;
begin
  Changed;
  RebuildList(FList.SelectedIndex);
end;

procedure TInspectorCollectionDialog.InspectItem(AItem: TObject);
begin
  FInspectedItem := AItem;
  if Assigned(FInspector) then
    TObjectInspector(FInspector).Component := AItem;
  if Assigned(FOnInspectItem) then
    FOnInspectItem(AItem);
end;

procedure TInspectorCollectionDialog.SetInspectorTarget(AIndex: Integer);
begin
  InspectItem(if (AIndex >= 0) and (AIndex < ItemCount) then ItemAt(AIndex) else nil);
end;

procedure TInspectorCollectionDialog.UpdateButtons;
begin
  var LCount := ItemCount;

  var LIndex := FList.SelectedIndex;
  var LHasSel := (LIndex >= 0) and (LIndex < LCount);

  FBtnDelete.Enabled := LHasSel;
  FBtnUp.Enabled := LHasSel and (LIndex > 0);
  FBtnDown.Enabled := LHasSel and (LIndex < LCount - 1);
end;

class function TInspectorCollectionDialog.Execute(ACollection: TCollection;
  const ACanApply: TInspectorApplyCheck): Boolean;
begin
  Result := False;
  if not Assigned(ACollection) then
  begin
    Exit;
  end;

  // 주의: 이 다이얼로그는 컬렉션을 직접(live) 편집한다 — 작업 사본이 없으므로 되쓰기 시점이 없다.
  //   따라서 승인(veto)은 "열기 전" 에 한 번 태우고, 거부되면 아예 열지 않는다.
  if Assigned(ACanApply) and (not ACanApply()) then
  begin
    Exit;
  end;

  var LDialog := TInspectorCollectionDialog.NewFor(ACollection);
  try
    LDialog.ShowModal;
    Result := LDialog.FModified;   // 편집은 live 반영 — 바뀐 게 있으면 호출자가 트리를 갱신한다
  finally
    LDialog.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TInspectorTreeNodesDialog'}
procedure TInspectorTreeNodesDialog.CreateControls;
begin
  FRoot := TTreeNodes(FCollection);
  inherited;

  FList.Visible := False;
  FTree := TTreeView.Create(Self);
  FTree.Parent := FPanelLeft;
  FTree.AlignWithMargins := True;
  FTree.Margins.SetBounds(Sc(PAD), Sc(PAD), 0, 0);
  FTree.Align := alClient;
  FTree.AllowDragReorder := True;
  FTree.AllowNodeEdit := True;
  FTree.TabStop := True;
  FTree.TabOrder := 0;
  FTree.OnNodeSelected := TreeNodeSelected;
  FTree.OnNodeMoved := TreeNodeMoved;
  FTree.OnNodeEdited := TreeNodeEdited;

  { 단추 다섯 — 추가 옆에 하위 추가 }
  FBtnAddChild := TButton.Create(Self);
  FBtnAddChild.Parent := FPanelButtons;
  FBtnAddChild.IconName := 'chevron-right';
  FBtnAddChild.Hint := SRes(@SInspectorTreeAddChild);
  FBtnAddChild.ShowHint := True;
  FBtnAddChild.TabStop := True;
  FBtnAddChild.OnClick := AddChildClick;
  var LButtons: TArray<TButton> := [FBtnAdd, FBtnAddChild, FBtnDelete, FBtnUp, FBtnDown];
  for var I := 0 to High(LButtons) do
  begin
    LButtons[I].SetBounds(Sc(PAD + (TREE_BTN_WIDTH + 4) * I), Sc(4), Sc(TREE_BTN_WIDTH), Sc(TOOL_BTN_HEIGHT));
    LButtons[I].TabOrder := I + 1;
  end;

  RebuildList(0);
end;

procedure TInspectorTreeNodesDialog.FillTree(AFrom, ATo: TTreeNodes);
begin
  for var LSource in AFrom do
  begin
    var LShown := ATo.Add(LSource.DisplayName);
    LShown.Data := LSource;
    FillTree(LSource.Children, LShown.Children);
  end;
end;

function TInspectorTreeNodesDialog.FindShown(ANodes: TTreeNodes; ANode: TTreeNode): TTreeNode;
begin
  Result := nil;
  for var LShown in ANodes do
  begin
    if LShown.Data = ANode then
    begin
      Exit(LShown);
    end;

    Result := FindShown(LShown.Children, ANode);
    if Result <> nil then
    begin
      Exit;
    end;
  end;
end;

procedure TInspectorTreeNodesDialog.RebuildList(ASelectIndex: Integer);
begin
  if FTree = nil then
  begin
    Exit;
  end;

  { 화면 트리는 대상의 사본이다 — 대상이 바뀔 때마다 다시 만든다 }
  FTree.Clear;
  FillTree(FRoot, FTree.RootNodes);
  FTree.FullExpand;
  if (FCurrent = nil) and (FRoot.Count > 0) then
  begin
    FCurrent := FRoot[0];
  end;

  Choose(FCurrent);
end;

procedure TInspectorTreeNodesDialog.Choose(ANode: TTreeNode);
begin
  FCurrent := ANode;
  if ANode <> nil then
  begin
    FTree.SelectNode(FindShown(FTree.RootNodes, ANode));
  end;

  FTree.Invalidate;
  InspectItem(ANode);
  UpdateButtons;
end;

procedure TInspectorTreeNodesDialog.TreeNodeSelected(ANode: TTreeNode);
begin
  FCurrent := if ANode = nil then nil else TTreeNode(ANode.Data);
  InspectItem(FCurrent);
  UpdateButtons;
end;

procedure TInspectorTreeNodesDialog.TreeNodeEdited(ANode: TTreeNode);
begin
  TTreeNode(ANode.Data).Text := ANode.Text;
  { 트리가 알림을 끝낸 뒤에 다시 만든다 — 여기서 지우면 트리가 들고 있는 노드가 사라진다 }
  PostMessage(Handle, CM_INSPECTOR_COLLECTION_REFRESH, 0, 0);
end;

procedure TInspectorTreeNodesDialog.TreeNodeMoved(ANode: TTreeNode);
begin
  var LNode := TTreeNode(ANode.Data);
  var LSiblings := if ANode.Parent = nil then FRoot else TTreeNode(ANode.Parent.Data).Children;
  var LShownSiblings := if ANode.Parent = nil then FTree.RootNodes else ANode.Parent.Children;
  LNode.Collection := LSiblings;
  LNode.Index := LShownSiblings.IndexOf(ANode);
  FCurrent := LNode;
  PostMessage(Handle, CM_INSPECTOR_COLLECTION_REFRESH, 0, 0);
end;

procedure TInspectorTreeNodesDialog.AddTo(ANodes: TTreeNodes);
begin
  FCurrent := ANodes.Add('Node' + IntToStr(ANodes.Count));
  Changed;
  RebuildList(0);
end;

procedure TInspectorTreeNodesDialog.DoAdd;
begin
  { 고른 노드와 같은 층, 맨 끝 (Delphi 의 New Item) }
  AddTo(if FCurrent = nil then FRoot else TTreeNodes(FCurrent.Collection));
end;

procedure TInspectorTreeNodesDialog.AddChild;
begin
  AddTo(if FCurrent = nil then FRoot else FCurrent.Children);
end;

procedure TInspectorTreeNodesDialog.AddChildClick(ASender: TObject);
begin
  AddChild;
end;

procedure TInspectorTreeNodesDialog.DoDelete;
begin
  if FCurrent = nil then
  begin
    Exit;
  end;

  var LGone := FCurrent;
  var LSiblings := TTreeNodes(LGone.Collection);
  var LIndex := LGone.Index;
  var LNext: TTreeNode := LGone.Parent;
  if LIndex + 1 < LSiblings.Count then
  begin
    LNext := LSiblings[LIndex + 1];
  end
  else if LIndex > 0 then
  begin
    LNext := LSiblings[LIndex - 1];
  end;

  // 주의: 곧 해제될 노드를 인스펙터가 붙들지 않게 먼저 뗀다.
  InspectItem(nil);
  FCurrent := LNext;
  LGone.Free;
  Changed;
  RebuildList(0);
end;

procedure TInspectorTreeNodesDialog.DoMove(ADelta: Integer);
begin
  if FCurrent = nil then
  begin
    Exit;
  end;

  var LNewIndex := FCurrent.Index + ADelta;
  if (LNewIndex < 0) or (LNewIndex >= FCurrent.Collection.Count) then
  begin
    Exit;
  end;

  FCurrent.Index := LNewIndex;
  Changed;
  RebuildList(0);
end;

procedure TInspectorTreeNodesDialog.UpdateButtons;
begin
  if FBtnAddChild = nil then
  begin
    Exit;
  end;

  FBtnAddChild.Enabled := FCurrent <> nil;
  FBtnDelete.Enabled := FCurrent <> nil;
  FBtnUp.Enabled := (FCurrent <> nil) and (FCurrent.Index > 0);
  FBtnDown.Enabled := (FCurrent <> nil) and (FCurrent.Index < FCurrent.Collection.Count - 1);
end;
{$ENDREGION}

var
  DialogsResStrings: array[0..11] of TResStringItem;

initialization
  DialogsResStrings[0].Res := @SInspectorStringsTitle; DialogsResStrings[0].Name := 'SInspectorStringsTitle';
  DialogsResStrings[1].Res := @SInspectorGraphicTitle; DialogsResStrings[1].Name := 'SInspectorGraphicTitle';
  DialogsResStrings[2].Res := @SInspectorGraphicLoad; DialogsResStrings[2].Name := 'SInspectorGraphicLoad';
  DialogsResStrings[3].Res := @SInspectorGraphicSave; DialogsResStrings[3].Name := 'SInspectorGraphicSave';
  DialogsResStrings[4].Res := @SInspectorGraphicClear; DialogsResStrings[4].Name := 'SInspectorGraphicClear';
  DialogsResStrings[5].Res := @SInspectorCollectionTitle; DialogsResStrings[5].Name := 'SInspectorCollectionTitle';
  DialogsResStrings[6].Res := @SInspectorCollectionAdd; DialogsResStrings[6].Name := 'SInspectorCollectionAdd';
  DialogsResStrings[7].Res := @SInspectorCollectionDelete; DialogsResStrings[7].Name := 'SInspectorCollectionDelete';
  DialogsResStrings[8].Res := @SInspectorCollectionUp; DialogsResStrings[8].Name := 'SInspectorCollectionUp';
  DialogsResStrings[9].Res := @SInspectorCollectionDown; DialogsResStrings[9].Name := 'SInspectorCollectionDown';
  DialogsResStrings[10].Res := @SInspectorTreeTitle; DialogsResStrings[10].Name := 'SInspectorTreeTitle';
  DialogsResStrings[11].Res := @SInspectorTreeAddChild; DialogsResStrings[11].Name := 'SInspectorTreeAddChild';
  RegisterLangStrings('Vcl.Inspector.Dialogs', DialogsResStrings);

finalization
  UnregisterLangStrings(DialogsResStrings);

end.
