/// <summary>
///   Radio button group control. The platform D2D version corresponding to VCL TRadioGroup.
///   Renders directly with D2D without child controls.
/// </summary>
/// <remarks>
///   Warning: the caption band, item layout, hit testing, hover, keyboard navigation and UIA exposure belong to
///   <see cref="TCustomItemGroup"/>. What remains here is only radio-ness: round glyphs, only one on at a
///   time, and moving with the arrows selects at once. <c>TCheckGroup</c> uses the same base.
/// </remarks>
unit Vcl.RadioGroup;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.Items,
  Vcl.ItemGroup,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>
  ///   Theme-aware radio button group. Corresponds to VCL TRadioGroup.
  ///   Renders directly with D2D without TRadioButton children.
  /// </summary>
  TCustomRadioGroup = class(TCustomItemGroup)
  private
    function  GetButton(AIndex: Integer): TItem;
  protected
    /// <summary>Round radio glyph. Delegated to the shared renderer (TGlyphs).</summary>
    procedure DrawItemGlyph(const AGlyphRect: TRect; AIndex: Integer); override;
    /// <summary>Only the selected item is on.</summary>
    function  IsItemOn(AIndex: Integer): Boolean; override;
    /// <summary>Pressing selects. Warning: pressing an already selected item again does not deselect it.</summary>
    procedure ActivateItem(AIndex: Integer); override;
    /// <summary>Moving with the arrows is selecting (the Windows radio group convention).</summary>
    procedure FocusItemChanged; override;
    function  ItemUIARole: TUIARole; override;
    function  ItemUIAPatterns: TUIAPatterns; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>One button, as in <c>Buttons[0].Enabled := False</c>. Raises an exception if out of range.</summary>
    /// <remarks>
    ///   Warning: in Delphi it is a <c>TRadioButton</c>, but this group draws without child controls, so it is an
    ///   item of <c>Items</c> (<c>Caption</c>, <c>Enabled</c>, <c>Color</c>, <c>IconName</c>, <c>Tag</c>).
    ///   Do not cast it to <c>TRadioButton</c>.
    /// </remarks>
    property Buttons[AIndex: Integer]: TItem read GetButton;
  end;

  /// <summary>A framed set of radio choices written as <c>Items</c>; the choice is <c>ItemIndex</c> (-1: none). <c>Columns</c> lays them side by side.</summary>
  [ComponentPlatforms(pfidWindows)]
  TRadioGroup = class(TCustomRadioGroup)
  published
    /// <summary>Background color. If not set, it is transparent and is not written to the form file.
/// <c>clDefault</c> reverts it.</summary>
    /// <remarks>The order with <c>Style</c> and CSS is at <see cref="TCustomControl.ChosenBackground"/>.</remarks>
    property Color;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Glyphs;
{$ENDREGION}

{$REGION 'TRadioGroup'}
constructor TCustomRadioGroup.Create(AOwner: TComponent);
begin
  inherited;

  { 아무것도 선택되지 않은 상태로 시작한다(기존 동작). }
  FocusIndex := -1;
end;

function TCustomRadioGroup.GetButton(AIndex: Integer): TItem;
begin
  Result := Items[AIndex] as TItem;
end;

procedure TCustomRadioGroup.DrawItemGlyph(const AGlyphRect: TRect; AIndex: Integer);
begin
  { 주의: 공용 글리프에 맡긴다 — 여기서 원과 점을 직접 그리면 TRadioButton 과
    모양이 달라지고 선 굵기가 DPI 로 스케일되지 않는다. }
  TGlyphs.DrawRadio(D2D, AGlyphRect,
    IsItemOn(AIndex), AIndex = HoverIndex, Enabled, CurrentPPI);
end;

function TCustomRadioGroup.IsItemOn(AIndex: Integer): Boolean;
begin
  Result := AIndex = FocusIndex;
end;

procedure TCustomRadioGroup.ActivateItem(AIndex: Integer);
begin
  { FocusIndex 는 베이스가 이미 옮겨 두었다. 라디오는 그것이 곧 선택이므로 통지만 한다.
    이미 선택된 항목을 다시 누른 것은 바뀐 것이 없다 — 알리지 않는다(VCL TRadioGroup 과 같다). }
  if AIndex = FPrevIndex then
  begin
    Exit;
  end;

  DoItemClick;
end;

procedure TCustomRadioGroup.FocusItemChanged;
begin
  DoItemClick;
end;

function TCustomRadioGroup.ItemUIARole: TUIARole;
begin
  Result := urRadioButton;
end;

function TCustomRadioGroup.ItemUIAPatterns: TUIAPatterns;
begin
  Result := [upSelectionItem, upInvoke];
end;
{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TRadioGroup]);

end.
