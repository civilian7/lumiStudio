/// <summary>
///   Auxiliary dialogs of the Object Inspector: TStrings editor, TGraphic editor, TCollection editor.
///   The editors (Vcl.Inspector.Editors) use this unit (direction: Editors → Dialogs). The interface of this unit
///   does not refer to the inspector control (Vcl.Inspector.pas) or the editors (to avoid cycles).
///   The collection dialog uses a nested inspector (TObjectInspector), but keeps that reference only in
///   implementation (in interface it would make the cycle Editors → Dialogs → Vcl.Inspector → Editors).
///   All forms create controls in code without a form file (TDialog + CreateNew).
/// </summary>
unit Vcl.Inspector.Dialogs;

interface

{$REGION 'uses'}
uses
  { first: so that TPicture and TImage here do not hide those of later units }
  Vcl.Base.Graphics,
  Vcl.Base.StdCtrls,
  System.SysUtils,
  System.Classes,
  System.Rtti,
  Winapi.Messages,
  Vcl.Graphics,
  Vcl.Bar,
  Vcl.Buttons,
  Vcl.Forms,
  Vcl.ListView,
  Vcl.Memo,
  Vcl.Panel,
  Vcl.TreeView,
  Vcl.WicImageView,
  Vcl.Inspector.Types;
{$ENDREGION}

resourcestring
  { On-screen text is a language resource: hard-coded, it shows Korean even in an IDE running in English (Vcl.Inspector.Dialogs.* of lang). }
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
  SInspectorCollectionItem = '항목';
  SInspectorTreeTitle = '트리 노드 편집';
  SInspectorTreeAddChild = '하위 추가';

const
  // Self message telling to redraw the list after a value changes in the nested inspector (DisplayName may change).
  // The hook (OnItemSetValue) fires "just before" the value is written, so refreshing there would read the old name.
  CM_INSPECTOR_COLLECTION_REFRESH = WM_USER + 731;

type
  /// <summary>
  ///   Approval callback called right after confirm (mrOk), just before applying to the target object. Returning False
  ///   does not apply. An editor connects the inspector's veto hook (OnItemSetValue) here.
  /// </summary>
  TInspectorApplyCheck = reference to function: Boolean;

  /// <summary>
  ///   Dialog that edits a TStrings property in a multi-line memo.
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
    /// <summary>Creates the string edit dialog. Keeps only a reference to AStrings.</summary>
    constructor CreateFor(AStrings: TStrings); reintroduce;

    /// <summary>
    ///   Shows the string edit dialog. Copies the current content into the memo to edit, and on OK writes it back to
    ///   AStrings (Assign). Changes nothing if cancelled or AStrings is nil.
    ///   If an exception occurs while writing back (read-only list etc.), logs it and returns False — exceptions are
    ///   not thrown out.
    /// </summary>
    /// <param name="AStrings">String list to edit (in/out)</param>
    /// <param name="ACanApply">
    ///   Approval callback just before writing back (nil allowed). If it returns False, nothing is written and False is returned.
    /// </param>
    /// <returns>True if OK was pressed and the content was actually applied</returns>
    class function Execute(AStrings: TStrings; const ACanApply: TInspectorApplyCheck = nil): Boolean;
    /// <summary>the text area (for tests)</summary>
    property Memo: TMemo read FMemo;
  end;

  /// <summary>
  ///   Dialog that edits a TGraphic (TBitmap/TIcon/TPngImage…) property with preview, load, save and clear.
  ///   Editing happens in an internal working copy (TPicture), and the target is changed only on OK.
  /// </summary>
  /// <remarks>
  ///   The base library's picture (<c>Vcl.Base.Graphics.TPicture</c>: TImage.Picture, a form's MDIBackground) is edited
  ///   in the same window too. It is a value with file bytes and file name, so the working copy is that class too.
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
    { only when editing the base library's picture: the working copy and its preview }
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
    /// <summary>Creates the graphic edit dialog. Keeps only a reference to AGraphic.</summary>
    constructor CreateFor(AGraphic: TGraphic); reintroduce; overload;
    /// <summary>Dialog that edits the base library's picture. APicture is copied into a working copy.</summary>
    constructor CreateFor(APicture: Vcl.Base.Graphics.TPicture); reintroduce; overload;
    destructor Destroy; override;

    /// <summary>
    ///   Shows the graphic edit dialog. Copies the current image into the working copy to edit, and on OK writes it back
    ///   to AGraphic (Assign). Changes nothing if cancelled or AGraphic is nil. If an exception occurs while writing
    ///   back (unconvertible format etc.), logs it and returns False —
    ///   exceptions are not thrown out.
    /// </summary>
    /// <param name="AGraphic">Graphic to edit (in/out)</param>
    /// <param name="ACanApply">
    ///   Approval callback just before writing back (nil allowed). If it returns False, nothing is written and False is returned.
    /// </param>
    /// <returns>True if OK was pressed and the image was actually applied</returns>
    class function Execute(AGraphic: TGraphic; const ACanApply: TInspectorApplyCheck = nil): Boolean; overload;
    /// <summary>Edits the base library's picture. The name of the picked file is kept too and written to the form file as <c>file("...")</c>.</summary>
    class function Execute(APicture: Vcl.Base.Graphics.TPicture; const ACanApply: TInspectorApplyCheck = nil): Boolean; overload;
  end;

  /// <summary>
  ///   TCollection property edit dialog (the counterpart of the Delphi IDE's collection editor). Pick items in the
  ///   left list to add, delete and reorder, and edit the selected TCollectionItem's properties in the nested Object
  ///   Inspector on the right.
  ///   Warning: design: this dialog edits the collection directly (live) — item classes vary, so a safe working
  ///   copy cannot be made (the Delphi IDE is the same). So there is no "Cancel", only "Close", and the approval
  ///   (veto) callback runs only once before the dialog opens.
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
    procedure DoListResize(ASender: TObject);
    function  InspectorSetValue(ASender: TObject; AItem: TInspectorItem; var AValue: TValue): Boolean;
    function  SelectedIndex: Integer;
  protected
    // A descendant (tree node editor) puts another view instead of the list and uses the same toolbar and inspector.
    FInspector: TComponent;   // the actual type is TObjectInspector: kept as TComponent to avoid a circular reference
    FList: TListView;
    FPanelLeft: TPanel;
    FToolAdd: TToolItem;
    FToolDelete: TToolItem;
    FToolDown: TToolItem;
    FToolUp: TToolItem;
    FTools: TToolBar;

    procedure SetInspectorTarget(AIndex: Integer);
    procedure InspectItem(AItem: TObject);
    procedure CreateControls; override;
    procedure InitializeNewForm; override;

    /// <summary>Marks as changed and calls OnChange.</summary>
    procedure Changed;
    procedure DoAdd; virtual;
    procedure DoDelete; virtual;
    procedure DoMove(ADelta: Integer); virtual;
    /// <summary>Refills the view to match the items.</summary>
    procedure RebuildList(ASelectIndex: Integer); virtual;
    procedure UpdateButtons; virtual;
    /// <summary>Fills the toolbar: add, (<see cref="AddMoreTools"/>), delete | up, down.</summary>
    procedure CreateTools; virtual;
    /// <summary>A descendant's buttons placed after the add button.</summary>
    procedure AddMoreTools; virtual;
    /// <summary>Columns of the list. The last column takes the remaining width.</summary>
    procedure CreateColumns; virtual;
    /// <summary>Fills the row of the AIndex-th item: by default the number and <see cref="ItemText"/>.</summary>
    procedure FillRow(AIndex: Integer; ARow: TListItem); virtual;

    // Item source: the collection by default. Descendants (the IDE's action list editor etc.) override it to edit other lists on the same screen.
    /// <summary>Number of items.</summary>
    function ItemCount: Integer; virtual;
    /// <summary>The AIndex-th item: shown by the nested inspector.</summary>
    function ItemAt(AIndex: Integer): TPersistent; virtual;
    /// <summary>Text shown in the list.</summary>
    function ItemText(AIndex: Integer): string; virtual;
    /// <summary>Creates a new item at the end. The return value is its position (an exception on failure).</summary>
    function AddItem: Integer; virtual;
    /// <summary>Removes the AIndex-th item (the nested inspector has already detached it).</summary>
    procedure DeleteItem(AIndex: Integer); virtual;
    /// <summary>Moves the AIndex-th item to ANewIndex.</summary>
    procedure MoveItem(AIndex, ANewIndex: Integer); virtual;
    /// <summary>Whether there was an item add, delete or move, or a value change.</summary>
    property Modified: Boolean read FModified;
  public
    /// <summary>
    ///   Each time there is an item add, delete or move, or a value change: a host shown non-modally (Show) (the IDE's
    ///   menu designer) reports the design as modified on each change (not once at close).
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property InspectedItem: TObject read FInspectedItem;
    property OnInspectItem: TProc<TObject> read FOnInspectItem write FOnInspectItem;
    procedure RefreshEditedItem;
    /// <summary>
    ///   Hook that receives and decorates the nested inspector (actual type TObjectInspector) of each newly opened
    ///   collection dialog — the host (IDE) hooks double-click and editors of event cells. It also applies to dialogs
    ///   created when opening an item's sub collection.
    ///   Warning: it is global — whoever set it restores nil after closing the dialog.
    /// </summary>
    class var OnConfigure: TProc<TComponent>;
    /// <summary>Creates the collection edit dialog. Keeps only a reference to ACollection.</summary>
    constructor CreateFor(ACollection: TCollection; AUseEmbeddedInspector: Boolean = True); reintroduce;
    /// <summary>The edit dialog fitting ACollection: the tree editor for tree nodes, otherwise the list editor.</summary>
    class function NewFor(ACollection: TCollection; AUseEmbeddedInspector: Boolean = True): TInspectorCollectionDialog;

    /// <summary>
    ///   Shows the collection edit dialog. Edits apply to the target collection immediately (live), so there is no
    ///   cancel — the approval callback (ACanApply) is called once before opening the dialog, and if refused the dialog
    ///   is not opened at all and False is returned.
    ///   Returns True if there was at least one item add, delete or reorder, or a value change in the nested inspector
    ///   (the caller then refreshes the inspector tree).
    /// </summary>
    /// <param name="ACollection">Collection to edit (in/out). Does nothing if nil.</param>
    /// <param name="ACanApply">Approval callback before opening (nil allowed). If it returns False, it is not opened.</param>
    /// <returns>True if editing actually changed the collection</returns>
    class function Execute(ACollection: TCollection; const ACanApply: TInspectorApplyCheck = nil): Boolean;
  end;

  /// <summary>
  ///   Tree node (TTreeNodes) editor: the counterpart of Delphi's TreeView Items Editor. Shows the tree as is on the
  ///   left, with add, add child, delete, move up and down, drag to change order and parent, and F2 to edit text; the
  ///   inspector on the right edits the selected node. Like the collection editor, it applies to the target directly.
  /// </summary>
  TInspectorTreeNodesDialog = class(TInspectorCollectionDialog)
  private
    FToolAddChild: TToolItem;
    FCurrent: TTreeNode;
    FTree: TTreeView;
    FRoot: TTreeNodes;

    procedure AddTo(ANodes: TTreeNodes);
    procedure FillTree(AFrom, ATo: TTreeNodes);
    function  FindShown(ANodes: TTreeNodes; ANode: TTreeNode): TTreeNode;
    procedure TreeNodeEdited(ANode: TTreeNode);
    procedure TreeNodeMoved(ANode: TTreeNode);
    procedure TreeNodeSelected(ANode: TTreeNode);
  protected
    procedure AddMoreTools; override;
    procedure CreateControls; override;
    procedure DoAdd; override;
    procedure DoDelete; override;
    procedure DoMove(ADelta: Integer); override;
    procedure RebuildList(ASelectIndex: Integer); override;
    procedure UpdateButtons; override;
  public
    /// <summary>Creates a node under the selected node (top level if none selected).</summary>
    procedure AddChild;
    /// <summary>Selects ANode (a node of the target tree).</summary>
    procedure Choose(ANode: TTreeNode);
    /// <summary>The tree on screen: a node's Data is the target node.</summary>
    property Tree: TTreeView read FTree;
    /// <summary>The target node selected now (nil if none).</summary>
    property Current: TTreeNode read FCurrent;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Math,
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
  TOOLBAR_HEIGHT = 30;
  COLUMN_MIN     = 80;
  COLUMN_SLACK   = 4;

  // 컬렉션 다이얼로그 버튼 Tag — DoBtnClick 분기 전용. 이름 있는 상수로 매직넘버를 없애고,
  // 여기 없는 Tag(툴바에 새 버튼을 추가하며 지정을 빠뜨린 경우)는 DoBtnClick 에서 아무 동작도
  // 하지 않는다(else 를 "닫기"로 두면 조용히 다이얼로그가 닫힌다).
  TAG_BTN_CLOSE  = 0;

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
  { Esc closes it, shown with Show too }
  FBtnClose.Cancel := True;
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

  FTools := TToolBar.Create(Self);
  FTools.Name := 'CollectionTools';
  FTools.Parent := FPanelLeft;   // 툴바를 먼저(alTop) → 목록이 남은 영역을 먹는다
  FTools.AlignWithMargins := True;
  FTools.Margins.SetBounds(Sc(PAD), Sc(4), 0, 0);
  FTools.Align := alTop;
  FTools.Height := Sc(TOOLBAR_HEIGHT);
  FTools.ShowHint := True;
  FTools.TabOrder := 1;

  FList := TListView.Create(Self);
  FList.Parent := FPanelLeft;
  FList.AlignWithMargins := True;
  FList.Margins.SetBounds(Sc(PAD), Sc(4), if FUseEmbeddedInspector then 0 else Sc(PAD), Sc(4));
  FList.Align := alClient;
  { 순서가 뜻인 목록이다 — 머리글을 눌러 섞이면 행과 항목이 어긋난다 }
  FList.HeaderSort := False;
  FList.TabStop := True;
  FList.TabOrder := 0;
  CreateColumns;
  FList.OnResize := DoListResize;
  FList.OnSelect := MapEvent(FList,
    procedure(ASender: TObject)
    begin
      SetInspectorTarget(FList.SelectedIndex);
      UpdateButtons;
    end);
  CreateTools;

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

procedure TInspectorCollectionDialog.CreateTools;
begin
  FToolAdd := FTools.AddButton('add', procedure begin DoAdd; end);
  FToolAdd.Hint := SRes(@SInspectorCollectionAdd);
  AddMoreTools;
  FToolDelete := FTools.AddButton('trash', procedure begin DoDelete; end);
  FToolDelete.Hint := SRes(@SInspectorCollectionDelete);
  FTools.AddSeparator;
  FToolUp := FTools.AddButton('arrow-up', procedure begin DoMove(-1); end);
  FToolUp.Hint := SRes(@SInspectorCollectionUp);
  FToolDown := FTools.AddButton('arrow-down', procedure begin DoMove(1); end);
  FToolDown.Hint := SRes(@SInspectorCollectionDown);
end;

procedure TInspectorCollectionDialog.AddMoreTools;
begin
end;

procedure TInspectorCollectionDialog.CreateColumns;
begin
  FList.Columns.Add('#', 40, taRightJustify);
  FList.Columns.Add(SRes(@SInspectorCollectionItem), 160);
end;

procedure TInspectorCollectionDialog.FillRow(AIndex: Integer; ARow: TListItem);
begin
  ARow.Caption := IntToStr(AIndex);
  ARow.SubItems.Add(ItemText(AIndex));
end;

procedure TInspectorCollectionDialog.DoListResize(ASender: TObject);
begin
  if FList.Columns.Count = 0 then
  begin
    Exit;
  end;

  { 마지막 열이 남는 폭 — 열 폭은 96DPI 논리값이다 }
  var LRest := MulDiv(FList.ClientWidth, 96, FList.CurrentPPI) - COLUMN_SLACK;
  for var I := 0 to FList.Columns.Count - 2 do
  begin
    Dec(LRest, FList.Columns[I].Width);
  end;

  FList.Columns[FList.Columns.Count - 1].Width := Max(COLUMN_MIN, LRest);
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
  var LIndex := Min(ASelectIndex, ItemCount - 1);
  if (LIndex < 0) and (ItemCount > 0) then
  begin
    LIndex := 0;
  end;

  { 다시 채우는 동안의 선택 알림은 옛 행을 가리킨다 — 끄고, 끝에 한 번 맞춘다 }
  var LOnSelect := FList.OnSelect;
  FList.OnSelect := nil;
  try
    FList.Items.BeginUpdate;
    try
      FList.Items.Clear;
      for var I := 0 to ItemCount - 1 do
      begin
        FillRow(I, FList.Items.Add);
      end;
    finally
      FList.Items.EndUpdate;
    end;

    FList.SelectedIndex := LIndex;
    if LIndex >= 0 then
    begin
      FList.EnsureVisible(LIndex);   // 추가/삭제/이동 후 새로 선택된 항목이 화면 밖에 남지 않도록 스크롤
    end;
  finally
    FList.OnSelect := LOnSelect;
  end;

  DoListResize(FList);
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
  Result := FCollection.Items[AIndex].DisplayName;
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

  FToolDelete.Enabled := LHasSel;
  FToolUp.Enabled := LHasSel and (LIndex > 0);
  FToolDown.Enabled := LHasSel and (LIndex < LCount - 1);
  FTools.Invalidate;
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
procedure TInspectorTreeNodesDialog.AddMoreTools;
begin
  FToolAddChild := FTools.AddButton('chevron-right', procedure begin AddChild; end);
  FToolAddChild.Hint := SRes(@SInspectorTreeAddChild);
end;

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
  FToolAddChild.Enabled := FCurrent <> nil;
  FToolDelete.Enabled := FCurrent <> nil;
  FToolUp.Enabled := (FCurrent <> nil) and (FCurrent.Index > 0);
  FToolDown.Enabled := (FCurrent <> nil) and (FCurrent.Index < FCurrent.Collection.Count - 1);
  FTools.Invalidate;
end;
{$ENDREGION}

var
  DialogsResStrings: array[0..12] of TResStringItem;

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
  DialogsResStrings[12].Res := @SInspectorCollectionItem; DialogsResStrings[12].Name := 'SInspectorCollectionItem';
  RegisterLangStrings('Vcl.Inspector.Dialogs', DialogsResStrings);

finalization
  UnregisterLangStrings(DialogsResStrings);

end.
