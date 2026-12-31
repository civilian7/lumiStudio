unit Vcl.FontStyleGroup;

// Multi toggle group for font attributes (bold, italic, ...). A specialization of TButtonGroup (bgmMultiToggle).

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.ButtonGroup,
  Vcl.FontTypes;
{$ENDREGION}

type
  /// <summary>
  ///   Button group that toggles six font styles independently. Each item is shown as an SVG icon, and toggling raises
  ///   the typed OnFeatureToggle event.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TFontStyleGroup = class(TButtonGroup)
  private
    FUpdating: Boolean;   // suppresses events while Features is being set

    FOnFeatureToggle: TFontFeatureEvent;

    function  GetFeatures: TFontFeatures;
    procedure SetFeatures(AValue: TFontFeatures);
    procedure HandleItemClick(ASender: TObject; AIndex: Integer; AItem: TButtonGroupItem);
  protected
    /// <summary>The constructor makes the six format buttons.</summary>
    /// <returns>Always True.</returns>
    function  HasDefaultItems: Boolean; override;
    /// <summary>Not written to the form file if it is still the six default buttons (including pressed states).</summary>
    /// <returns>True if any one differs.</returns>
    function  IsItemsStored: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Sets the on state of the given attribute (no event raised).</summary>
    procedure SetFeature(AFeature: TFontFeature; AOn: Boolean);

    /// <summary>Set of attributes that are on now. Setting it reflects each item's Down and raises no event.</summary>
    property Features: TFontFeatures read GetFeatures write SetFeatures;
  published
    /// <summary>Each format button toggles on and off on its own - multi toggle is the default.</summary>
    property Mode default bgmMultiToggle;
    /// <summary>Raised when the user toggles an attribute button.</summary>
    property OnFeatureToggle: TFontFeatureEvent read FOnFeatureToggle write FOnFeatureToggle;
  end;

implementation

const
  { Ord(TFontFeature) 순서와 일치.
    주의: 이름은 <b>Vcl.Svg 의 내장 아이콘 이름</b>(format-*)과 정확히 같아야 한다. 항목
    캡션이 빈 문자열이라, 내장에 없는 이름(접두어 없는 'bold' 등)을 쓰면 <b>버튼 6개가
    통째로 빈칸</b>이 된다(무엇을 누르는 버튼인지 알 수 없다).
    앱이 자기 아이콘으로 바꾸려면 생성 후 Items[I].IconName 을 대입하면 된다. }
  CFeatureIcons: array[TFontFeature] of string = (
    'format-bold',
    'format-italic',
    'format-underline',
    'format-strikethrough',
    'format-superscript',
    'format-subscript'
  );

constructor TFontStyleGroup.Create(AOwner: TComponent);
begin
  inherited;

  Mode := bgmMultiToggle;
  for var LFeature := Low(TFontFeature) to High(TFontFeature) do
  begin
    var LItem := Items.Add('', CFeatureIcons[LFeature]);
    LItem.Tag := Ord(LFeature);
  end;

  OnItemClick := HandleItemClick;
end;

function TFontStyleGroup.HasDefaultItems: Boolean;
begin
  Result := True;
end;

function TFontStyleGroup.IsItemsStored: Boolean;
begin
  if Items.Count <> Ord(High(TFontFeature)) + 1 then
  begin
    Exit(True);
  end;

  for var LFeature := Low(TFontFeature) to High(TFontFeature) do
  begin
    var LItem := Items[Ord(LFeature)];
    if (LItem.Caption <> '') or (LItem.IconName <> CFeatureIcons[LFeature]) or (LItem.Tag <> Ord(LFeature))
      or LItem.Down or not LItem.Enabled or (LItem.ImageIndex <> -1) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TFontStyleGroup.GetFeatures: TFontFeatures;
begin
  Result := [];
  for var I := 0 to Items.Count - 1 do
  begin
    if Items[I].Down then
    begin
      Include(Result, TFontFeature(Items[I].Tag));
    end;
  end;
end;

procedure TFontStyleGroup.SetFeatures(AValue: TFontFeatures);
begin
  FUpdating := True;
  try
    for var I := 0 to Items.Count - 1 do
    begin
      Items[I].Down := TFontFeature(Items[I].Tag) in AValue;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TFontStyleGroup.SetFeature(AFeature: TFontFeature; AOn: Boolean);
begin
  var LFeatures := GetFeatures;
  if AOn then
  begin
    Include(LFeatures, AFeature);
  end
  else
  begin
    Exclude(LFeatures, AFeature);
  end;

  SetFeatures(LFeatures);
end;

procedure TFontStyleGroup.HandleItemClick(ASender: TObject; AIndex: Integer; AItem: TButtonGroupItem);
begin
  if FUpdating then
  begin
    Exit;
  end;

  // ToggleItem 이 MouseUp 경로에서 OnItemClick 발화 전에 Down 을 이미 반전하므로
  // AItem.Down 은 토글 반영 후(최신) 값이다.
  if Assigned(FOnFeatureToggle) then
  begin
    FOnFeatureToggle(Self, TFontFeature(AItem.Tag), AItem.Down);
  end;
end;

end.
