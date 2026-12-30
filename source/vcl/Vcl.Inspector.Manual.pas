/// <summary>
///   Manual item source: fills targets without Delphi RTTI (JS objects, script components of the form designer, JSON
///   schemas etc.) with categories and items for editing. It absorbs into the new source architecture the valid uses
///   of the old controls/src/SCObjectInspector.pas (string-based manual build).
///   Items without PropTypeInfo are handled by TManualInspectorEditor of this unit through the global fallback of
///   Vcl.Inspector.Editors (RegisterFallbackInspectorEditor).
/// </summary>
unit Vcl.Inspector.Manual;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.Generics.Collections,
  Vcl.Inspector.Types,
  Vcl.Inspector.Editors;
{$ENDREGION}

type
  /// <summary>Edit kind of a manual property item.</summary>
  TManualPropKind = (
    mpkString,
    mpkInteger,
    mpkFloat,
    mpkBoolean,
    mpkEnum,
    mpkText,
    mpkEvent
  );

  /// <summary>
  ///   Value/option holder of a manual item. It hangs on the TInspectorItem.Data slot, but the node does not own it
  ///   (see the Data property of Vcl.Inspector.Types), so TManualInspectorSource owns and frees it separately in a
  ///   TObjectList.
  /// </summary>
  TManualValue = class
  private
    FKind: TManualPropKind;
    FLabels: TStringList;
    FOptions: TStringList;
    FValue: string;
    FEmphasized: Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Edit kind of this item.</summary>
    property Kind: TManualPropKind read FKind write FKind;
    /// <summary>List of display labels paired with Options when mpkEnum.</summary>
    property Labels: TStringList read FLabels;
    /// <summary>List of selectable raw values when mpkEnum.</summary>
    property Options: TStringList read FOptions;
    /// <summary>Current value (always stored as a string).</summary>
    property Value: string read FValue write FValue;
    /// <summary>If True, the value is drawn bold (not the default: e.g. a value the build configuration set itself).</summary>
    property Emphasized: Boolean read FEmphasized write FEmphasized;
  end;

  /// <summary>
  ///   Source that fills targets without Delphi RTTI with categories and items for editing.
  ///   Build the definition tree in advance with AddCategory/AddProperty; BuildRoot then copies this definition each
  ///   time and passes it to the control (the source keeps owning the definition tree — safe even if BuildRoot is
  ///   called several times by Source reassignment or UpdateProperties). Value holders (TManualValue) are owned and
  ///   freed in a separate list referenced by both definition and copy nodes.
  /// </summary>
  TManualInspectorSource = class(TInterfacedObject, IInspectorSource)
  private
    FInspector: TComponent;
    FRoots: TInspectorItemList;           // permanent definition tree (owned): BuildRoot passes a copy each time
    FValues: TObjectList<TManualValue>;   // owns the Data holders (nodes do not)

    function  CloneItem(ASource: TInspectorItem; AParent: TInspectorItem): TInspectorItem;
    function  ValueOf(AItem: TInspectorItem): TManualValue;
  public
    /// <summary>Creates an empty source. Fill items with AddCategory/AddProperty.</summary>
    constructor Create;
    destructor Destroy; override;

    { IInspectorSource }
    /// <summary>Attaches to an inspector. AInspector is a TCustomObjectInspector.</summary>
    procedure Attach(AInspector: TComponent);
    /// <summary>Detaches from the inspector.</summary>
    procedure Detach;
    /// <summary>Copies the definition tree into AItems (children filled at once: no lazy expansion).</summary>
    procedure BuildRoot(AItems: TInspectorItemList);
    /// <summary>A manual source has no child expansion (BuildRoot already fills all children): no-op.</summary>
    procedure BuildChildren(AItem: TInspectorItem);
    /// <summary>Returns the item's current value as a string TValue.</summary>
    function  GetValue(AItem: TInspectorItem): TValue;
    /// <summary>Stores the value in the item as a string. False if read-only or there is no holder.</summary>
    function  SetValue(AItem: TInspectorItem; const AValue: TValue): Boolean;
    /// <summary>Value cell display string. mpkEnum is normalized to the label, mpkBoolean to 'True'/'False'.</summary>
    function  GetValueText(AItem: TInspectorItem): string;
    /// <summary>Whether the item is read-only (the value computed in AddProperty).</summary>
    function  IsReadOnly(AItem: TInspectorItem): Boolean;
    /// <summary>False only for items emphasized with SetEmphasisOf (value bold), otherwise True.</summary>
    function  IsDefaultValue(AItem: TInspectorItem): Boolean;

    /// <summary>Adds a category item at the top level.</summary>
    /// <param name="AName">Category identifier (based on QualifiedName; the key that preserves expanded state).</param>
    /// <param name="ACaption">Category name shown on screen.</param>
    /// <returns>The added category item. Used as the ACategory argument of AddProperty.</returns>
    function  AddCategory(const AName, ACaption: string): TInspectorItem;
    /// <summary>Adds a manual property item under ACategory.</summary>
    /// <param name="ACategory">Parent category made with AddCategory.</param>
    /// <param name="AName">Property name (also used as the display caption).</param>
    /// <param name="AKind">Edit kind. For mpkEnum, call SetEnumOptions next.</param>
    /// <returns>The added property item. Used as the AItem argument of SetValueOf/GetValueOf.</returns>
    function  AddProperty(ACategory: TInspectorItem; const AName: string; AKind: TManualPropKind): TInspectorItem;
    /// <summary>Returns the current value of AItem as a string (empty if there is no holder).</summary>
    function  GetValueOf(AItem: TInspectorItem): string;
    /// <summary>Makes AItem mpkEnum and sets the list of selectable values/labels.</summary>
    /// <param name="AItem">Item made with AddProperty.</param>
    /// <param name="AValues">List of raw values to store.</param>
    /// <param name="ALabels">List of labels to show. If shorter than AValues, the remaining items use the value itself as the label.</param>
    procedure SetEnumOptions(AItem: TInspectorItem; const AValues, ALabels: array of string);
    /// <summary>Sets AItem's value directly as a string (does nothing if there is no holder).</summary>
    procedure SetValueOf(AItem: TInspectorItem; const AValue: string);
    /// <summary>Sets whether to draw AItem's value bold (as a non-default value).</summary>
    procedure SetEmphasisOf(AItem: TInspectorItem; AEmphasized: Boolean);
  end;

  /// <summary>
  ///   Global fallback editor of items without PropTypeInfo (manual source items). Branches the display and edit style
  ///   by TManualValue.Kind of AItem.Data. If Data is not a TManualValue (not a manual source item), it safely does
  ///   nothing.
  /// </summary>
  TManualInspectorEditor = class(TInspectorEditor)
  private
    /// <summary>Value holder of the current item. nil if not a TManualValue.</summary>
    function  ManualValue: TManualValue;
  public
    /// <summary>Check state of a boolean item. False if not boolean.</summary>
    function  Checked: Boolean; override;
    /// <summary>Inverts and stores the check value of a boolean item. False if not boolean.</summary>
    function  ExtraClick: Boolean; override;
    /// <summary>Returns the check box attribute for a boolean item.</summary>
    function  GetAttributes: TInspectorEditorAttributes; override;
    /// <summary>Returns a drop-down for enumerations, no editing for booleans and events (booleans only by check box), and text editing otherwise.</summary>
    function  GetEditKind: TInspectorEditKind; override;
    /// <summary>Adds the choices of an enumeration item to AList. Labels as text, original indexes as Objects.</summary>
    procedure GetValues(AList: TStrings); override;
    /// <summary>Checks the input text according to the item kind and stores it as the value. False if the check fails.</summary>
    function  SetValueText(const AText: string): Boolean; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Log;
{$ENDREGION}

{$REGION 'TManualValue'}
constructor TManualValue.Create;
begin
  inherited Create;
  FLabels := TStringList.Create;
  FOptions := TStringList.Create;
end;

destructor TManualValue.Destroy;
begin
  FreeAndNil(FOptions);
  FreeAndNil(FLabels);
  inherited;
end;
{$ENDREGION}

{$REGION 'TManualInspectorSource'}
constructor TManualInspectorSource.Create;
begin
  inherited Create;
  FRoots := TInspectorItemList.Create(True);
  FValues := TObjectList<TManualValue>.Create(True);
end;

destructor TManualInspectorSource.Destroy;
begin
  // 주의: FValues(홀더)와 FRoots(정의 트리) 는 서로 독립 소유다 — 어느 쪽을 먼저 해제해도
  //   상대를 건드리지 않는다(Data 는 노드가 소유하지 않으므로 TInspectorItem.Destroy 가
  //   FValues 의 홀더를 건드리지 않는다).
  FreeAndNil(FValues);
  FreeAndNil(FRoots);
  inherited;
end;

procedure TManualInspectorSource.Attach(AInspector: TComponent);
begin
  FInspector := AInspector;
end;

procedure TManualInspectorSource.Detach;
begin
  FInspector := nil;
end;

procedure TManualInspectorSource.BuildRoot(AItems: TInspectorItemList);
begin
  for var LRoot in FRoots do
  begin
    AItems.Add(CloneItem(LRoot, nil));
  end;
end;

procedure TManualInspectorSource.BuildChildren(AItem: TInspectorItem);
begin
  // 수동 소스는 하위 전개가 없다 — BuildRoot(CloneItem) 에서 이미 모든 자식을 채운다.
end;

function TManualInspectorSource.CloneItem(ASource: TInspectorItem;
  AParent: TInspectorItem): TInspectorItem;
begin
  if Assigned(AParent) then
  begin
    Result := AParent.AddChild;
  end
  else
  begin
    Result := TInspectorItem.Create(nil);   // 호출자(BuildRoot)가 AItems 에 넣어 소유
  end;

  Result.Name := ASource.Name;
  Result.Caption := ASource.Caption;
  Result.Kind := ASource.Kind;
  Result.Data := ASource.Data;   // 값 홀더 공유 — 정의 노드와 복제 노드 모두 같은 TManualValue 를 가리킨다
  Result.ReadOnly := ASource.ReadOnly;
  Result.Expandable := ASource.Expandable;
  Result.Expanded := ASource.Expanded;
  Result.ChildrenBuilt := True;
  Result.QualifiedName := ASource.QualifiedName;

  for var LChild in ASource.Children do
  begin
    CloneItem(LChild, Result);
  end;
end;

function TManualInspectorSource.GetValue(AItem: TInspectorItem): TValue;
begin
  Result := TValue.Empty;
  var LValue := ValueOf(AItem);
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  Result := TValue.From<string>(LValue.Value);
end;

function TManualInspectorSource.SetValue(AItem: TInspectorItem; const AValue: TValue): Boolean;
begin
  Result := False;
  if IsReadOnly(AItem) then
  begin
    Exit;
  end;

  var LValue := ValueOf(AItem);
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  try
    LValue.Value := AValue.AsString;
    Result := True;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('수동 항목 값 설정 실패: %s (%s: %s)',
        [AItem.QualifiedName, E.ClassName, E.Message]), 'Inspector');
      Result := False;   // 예외를 밖으로 던지지 않는다(포커스 전환 중 상태 꼬임 방지)
    end;
  end;
end;

function TManualInspectorSource.GetValueText(AItem: TInspectorItem): string;
begin
  Result := '';
  var LValue := ValueOf(AItem);
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  case LValue.Kind of
    mpkBoolean:
      begin
        Result := BoolToStr(SameText(LValue.Value, 'True'), True);
      end;
    mpkEnum:
      begin
        var LIdx := LValue.Options.IndexOf(LValue.Value);
        if (LIdx >= 0) and (LIdx < LValue.Labels.Count) then
        begin
          Result := LValue.Labels[LIdx];
        end
        else
        begin
          Result := LValue.Value;
        end;
      end;
  else
    Result := LValue.Value;
  end;
end;

function TManualInspectorSource.IsReadOnly(AItem: TInspectorItem): Boolean;
begin
  Result := True;
  if not Assigned(AItem) then
  begin
    Exit;
  end;

  Result := AItem.ReadOnly;
end;

function TManualInspectorSource.IsDefaultValue(AItem: TInspectorItem): Boolean;
begin
  var LValue := ValueOf(AItem);
  Result := not (Assigned(LValue) and LValue.Emphasized);
end;

procedure TManualInspectorSource.SetEmphasisOf(AItem: TInspectorItem; AEmphasized: Boolean);
begin
  var LValue := ValueOf(AItem);
  if Assigned(LValue) then
  begin
    LValue.Emphasized := AEmphasized;
  end;
end;

function TManualInspectorSource.AddCategory(const AName, ACaption: string): TInspectorItem;
begin
  Result := TInspectorItem.Create(nil);
  Result.Kind := iikCategory;
  Result.Name := AName;
  Result.Caption := ACaption;
  Result.QualifiedName := AName + '.';
  Result.Expanded := True;
  Result.Expandable := True;
  Result.ChildrenBuilt := True;   // T8 규약 — 카테고리는 즉시 자식이 채워진 것으로 표시한다
  Result.ReadOnly := True;

  FRoots.Add(Result);
end;

function TManualInspectorSource.AddProperty(ACategory: TInspectorItem; const AName: string;
  AKind: TManualPropKind): TInspectorItem;
begin
  Result := ACategory.AddChild;
  Result.Kind := iikProperty;
  Result.Name := AName;
  Result.Caption := AName;
  Result.QualifiedName := ACategory.QualifiedName + AName;
  Result.Expandable := False;
  Result.ChildrenBuilt := True;
  Result.ReadOnly := AKind = mpkEvent;   // mpkEvent 는 표시만(편집 불가)

  var LValue := TManualValue.Create;
  LValue.Kind := AKind;
  FValues.Add(LValue);   // 소유권은 FValues 가 갖는다 — Result.Data 는 비소유 참조
  Result.Data := LValue;
end;

function TManualInspectorSource.GetValueOf(AItem: TInspectorItem): string;
begin
  Result := '';
  var LValue := ValueOf(AItem);
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  Result := LValue.Value;
end;

procedure TManualInspectorSource.SetEnumOptions(AItem: TInspectorItem;
  const AValues, ALabels: array of string);
begin
  var LValue := ValueOf(AItem);
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  LValue.Kind := mpkEnum;
  LValue.Options.Clear;
  LValue.Labels.Clear;

  for var I := 0 to High(AValues) do
  begin
    LValue.Options.Add(AValues[I]);
    if I <= High(ALabels) then
    begin
      LValue.Labels.Add(ALabels[I]);
    end
    else
    begin
      LValue.Labels.Add(AValues[I]);   // 라벨이 모자라면 값 자체를 라벨로 쓴다
    end;
  end;
end;

procedure TManualInspectorSource.SetValueOf(AItem: TInspectorItem; const AValue: string);
begin
  var LValue := ValueOf(AItem);
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  LValue.Value := AValue;
end;

function TManualInspectorSource.ValueOf(AItem: TInspectorItem): TManualValue;
begin
  Result := nil;
  if not Assigned(AItem) then
  begin
    Exit;
  end;

  if not (AItem.Data is TManualValue) then
  begin
    Exit;
  end;

  Result := TManualValue(AItem.Data);
end;
{$ENDREGION}

{$REGION 'TManualInspectorEditor'}
function TManualInspectorEditor.Checked: Boolean;
begin
  Result := False;
  var LValue := ManualValue;
  if not Assigned(LValue) or (LValue.Kind <> mpkBoolean) then
  begin
    Exit;
  end;

  Result := SameText(LValue.Value, 'True');
end;

function TManualInspectorEditor.ExtraClick: Boolean;
begin
  Result := False;
  var LValue := ManualValue;
  if not Assigned(LValue) or (LValue.Kind <> mpkBoolean) then
  begin
    Exit;
  end;

  Result := SetValueRaw(TValue.From<string>(BoolToStr(not Checked, True)));
end;

function TManualInspectorEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := [];
  var LValue := ManualValue;
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  if LValue.Kind = mpkBoolean then
  begin
    Result := [ieaCheckBox];
  end;
end;

function TManualInspectorEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekText;
  var LValue := ManualValue;
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  case LValue.Kind of
    mpkEnum:
      begin
        Result := iekDropDown;
      end;
    mpkBoolean, mpkEvent:
      begin
        Result := iekNone;   // 불리언은 체크박스로만, 이벤트는 표시만
      end;
  end;
end;

procedure TManualInspectorEditor.GetValues(AList: TStrings);
begin
  var LValue := ManualValue;
  if not Assigned(LValue) or (LValue.Kind <> mpkEnum) then
  begin
    Exit;
  end;

  for var I := 0 to LValue.Options.Count - 1 do
  begin
    var LLabelText := LValue.Options[I];
    if I < LValue.Labels.Count then
    begin
      LLabelText := LValue.Labels[I];
    end;

    AList.AddObject(LLabelText, TObject(I));
  end;
end;

function TManualInspectorEditor.ManualValue: TManualValue;
begin
  Result := nil;
  if not Assigned(Item) then
  begin
    Exit;
  end;

  if not (Item.Data is TManualValue) then
  begin
    Exit;
  end;

  Result := TManualValue(Item.Data);
end;

function TManualInspectorEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var LValue := ManualValue;
  if not Assigned(LValue) then
  begin
    Exit;
  end;

  case LValue.Kind of
    mpkInteger:
      begin
        var LIntValue: Int64;
        if not TryStrToInt64(AText, LIntValue) then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<string>(AText));
      end;
    mpkFloat:
      begin
        var LFloatValue: Double;
        if not TryStrToFloat(AText, LFloatValue) then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<string>(AText));
      end;
    mpkString, mpkText:
      begin
        Result := SetValueRaw(TValue.From<string>(AText));
      end;
    mpkEnum:
      begin
        var LIdx := LValue.Labels.IndexOf(AText);
        if LIdx < 0 then
        begin
          LIdx := LValue.Options.IndexOf(AText);   // 라벨이 아니라 원시값이 들어온 경우도 허용
        end;

        if (LIdx < 0) or (LIdx >= LValue.Options.Count) then
        begin
          Exit;
        end;

        Result := SetValueRaw(TValue.From<string>(LValue.Options[LIdx]));
      end;
  else
    Result := False;   // mpkBoolean/mpkEvent — 텍스트 편집 불가
  end;
end;
{$ENDREGION}

initialization
  RegisterFallbackInspectorEditor(TManualInspectorEditor);

end.
