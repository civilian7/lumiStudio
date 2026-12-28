/// <summary>
///   라디오 버튼 그룹 컨트롤. VCL TRadioGroup 대응 SC D2D 버전.
///   자식 컨트롤 없이 D2D로 직접 렌더링합니다.
/// </summary>
/// <remarks>
///   주의: 캡션 띠·항목 배치·히트테스트·호버·키보드 탐색·UIA 노출은
///   <see cref="TCustomItemGroup"/> 이 갖는다. 여기 남은 것은 <b>라디오다움</b>뿐이다 —
///   동그란 글리프, 한 번에 하나만 켜짐, 화살표로 옮기면 곧 선택.
///   같은 베이스를 <c>TCheckGroup</c> 이 쓴다.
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
  ///   테마 지원 라디오 버튼 그룹. VCL TRadioGroup 대응.
  ///   TRadioButton 자식 없이 D2D로 직접 렌더링합니다.
  /// </summary>
  TCustomRadioGroup = class(TCustomItemGroup)
  private
    function  GetButton(AIndex: Integer): TItem;
  protected
    /// <summary>동그란 라디오 글리프. 공용 렌더러(TGlyphs)에 위임한다.</summary>
    procedure DrawItemGlyph(const AGlyphRect: TRect; AIndex: Integer); override;
    /// <summary>선택된 항목 하나만 켜져 있다.</summary>
    function  IsItemOn(AIndex: Integer): Boolean; override;
    /// <summary>누르면 선택된다. 주의: 이미 선택된 항목을 다시 눌러도 해제되지 않는다.</summary>
    procedure ActivateItem(AIndex: Integer); override;
    /// <summary>화살표로 옮기는 것이 곧 선택이다(윈도우 라디오 그룹의 관용).</summary>
    procedure FocusItemChanged; override;
    function  ItemUIARole: TUIARole; override;
    function  ItemUIAPatterns: TUIAPatterns; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>단추 하나 — <c>Buttons[0].Enabled := False</c>. 범위를 벗어나면 예외다.</summary>
    /// <remarks>
    ///   주의: 델파이에서는 <c>TRadioButton</c> 이지만 이 그룹은 자식 컨트롤 없이 그리므로 <c>Items</c> 의 항목이다
    ///   (<c>Caption</c>·<c>Enabled</c>·<c>Color</c>·<c>IconName</c>·<c>Tag</c>). <c>TRadioButton</c> 으로 바꿔 부르지 말 것.
    /// </remarks>
    property Buttons[AIndex: Integer]: TItem read GetButton;
  end;

  [ComponentPlatforms(pfidWindows)]
  TRadioGroup = class(TCustomRadioGroup)
  published
    /// <summary>바탕색. 정하지 않으면 비쳐 보이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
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
