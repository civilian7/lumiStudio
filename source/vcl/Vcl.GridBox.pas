/// <summary>
///   Grid box <c>TGridBox</c> with title, collapse and footer - an assembly of a <c>TContentPanel</c> whose body is a
///   <c>TGridPanel</c>.
/// </summary>
/// <remarks>
///   <para>There is no new behavior at all. Title, description, collapse/expand, footer and title line buttons are all
///   from <c>TContentPanel</c>, and cell dividing, cell merging and cell text are all from <c>TGridPanel</c>. All this
///   unit does is connect the two in advance - so that putting just one control on the form is enough.</para>
///
///   <para>Warning: do not make the title a row of the grid. Merging the first row and using it as a title pushes data
///   row numbers by one, and the work of matching background, corners and merge lines differently just for the title
///   keeps coming. The title belongs to the frame, not the content.</para>
///
///   <para>The same composition can be assembled by hand - put a <c>TContentPanel</c> on the form and a
///   <c>TGridPanel</c> inside it as <c>alClient</c> and it is the same as this component. That one can put other
///   things besides the grid in the body; this one finishes with one component.</para>
/// </remarks>
unit Vcl.GridBox;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.ContentPanel,
  Vcl.GridPanel;
{$ENDREGION}

type
  /// <summary>
  ///   Grid box with a title line and footer. A <c>TContentPanel</c> whose body is fixed to one <see cref="Grid"/>.
  /// </summary>
  /// <remarks>
  ///   <para>Controls placed on this box in the designer become children of the grid - which cell they go in is
  ///   decided in <c>Grid.ControlCollection</c>.</para>
  ///   <para>Collapsing sets <see cref="TContentPanel.CollapseMode"/> to <c>ccmBody</c> to hide the whole grid
  ///   (different from the default that collapses only the description). So stacking these boxes as <c>alTop</c> makes
  ///   an accordion.</para>
  /// </remarks>
  /// <example>
  ///   <code>
  ///   var LBox := TGridBox.Create(Self);
  ///   LBox.Parent := Self;              // Parent first
  ///   LBox.Align := alTop;
  ///   LBox.Title.Text := '진료 접수';
  ///   LBox.Grid.ControlCollection.AddText(0, 0, '환자명');
  ///   </code>
  /// </example>
  [ComponentPlatforms(pfidWindows)]
  TGridBox = class(TContentPanel)
  private
    FGrid: TGridPanel;
  protected
    /// <summary>Container that holds children read from the form file - the grid.</summary>
    function  GetChildParent: TComponent; override;
    /// <summary>Right before writing, sets the grid's Explicit size to the current size.</summary>
    /// <remarks>
    ///   Warning: the grid is always <c>alClient</c>, so the Explicit values are not used, but its size changes only by
    ///   alignment, so the 0 from creation remains. Left as is, <c>Grid.ExplicitWidth = 0</c> goes into the form file,
    ///   vanishes on reading, and the form looks changed on every save.
    /// </remarks>
    /// <param name="Writer">The writer.</param>
    procedure WriteState(Writer: TWriter); override;
  public
    { Warning: public in the ancestor (TContentPanel), so narrowing to protected here gives H2269 - and even narrowed,
      referring through the ancestor type still shows it, so it does not get narrowed. }
    /// <summary>In addition to the children the ancestor passes, passes those placed in the grid that are owned by
/// <c>Root</c> - so they are recorded in the form file.</summary>
    /// <remarks>
    ///   Warning: a pair with <see cref="GetChildParent"/> - take them out on write and return them to the same place
    ///   on read for the round trip to hold. The same reason as the ancestor (<c>TContentPanel</c>) doing the same for
    ///   the body section.
    /// </remarks>
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
    /// <summary>
    ///   Creates the box and fits the inner grid into the body. Collapse mode is <c>ccmBody</c> (collapses with the
    ///   grid).
    /// </summary>
    /// <param name="AOwner">Owner. Usually the form.</param>
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>
    ///   Body grid. Column, row and cell definitions are done here (expands in the Object Inspector).
    /// </summary>
    /// <remarks>
    ///   Warning: a subcomponent, so do not free it - the box creates it and the box destroys it.
    ///   It cannot be swapped for another grid. For screens that need that, use the <c>TContentPanel</c> +
    ///   <c>TGridPanel</c> combination instead of this box.
    /// </remarks>
    property Grid: TGridPanel read FGrid;
    /// <summary>Opens and closes the whole grid with the title line - the default of this box.</summary>
    property CollapseMode default ccmBody;
  end;

implementation

{$REGION 'TGridBox'}

constructor TGridBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 제목 줄로 격자를 통째로 여닫는다 — 조상의 기본값(설명만 접기)은 이 상자에선 뜻이 없다. }
  CollapseMode := ccmBody;

  FGrid := TGridPanel.Create(Self);
  FGrid.Name := 'Grid';
  FGrid.SetSubComponent(True);   { OI 에서 펼쳐지고, 값이 상자의 .dfm 에 함께 실린다 }

  { SetContent 가 Parent(본문 섹션) → alClient 순으로 붙인다 — 헤더/푸터를 침범하지 않는다. }
  SetContent(FGrid);
end;

type
  TControlAccess = class(TControl);

procedure TGridBox.WriteState(Writer: TWriter);
begin
  if Assigned(FGrid) then
  begin
    TControlAccess(FGrid).UpdateExplicitBounds;
  end;

  inherited;
end;

function TGridBox.GetChildParent: TComponent;
begin
  Result := FGrid;
end;

procedure TGridBox.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  { 조상이 패널 직속(HeaderContent 등)과 본문 섹션 직속을 넘긴다. 격자는 우리 소유라
    거기에 끼지 않으므로, 격자의 자식은 여기서 따로 넘긴다. }
  inherited GetChildren(Proc, Root);

  if not Assigned(FGrid) then
  begin
    Exit;
  end;

  for var I := 0 to FGrid.ControlCount - 1 do
  begin
    if FGrid.Controls[I].Owner = Root then
    begin
      Proc(FGrid.Controls[I]);
    end;
  end;
end;

{$ENDREGION}

end.
