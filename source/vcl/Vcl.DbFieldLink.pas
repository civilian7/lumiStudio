unit Vcl.DbFieldLink;

// TDBFieldLink — managed record encapsulating ownership, wiring and release of a TFieldDataLink.
// Gathers in one place the DataField/DataSource/Field access that the 10 TDb* data-bound controls need in common
// and the cleanup logic when the DataSource is removed.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.DBCtrls,
  Data.DB,
  System.DataBinding,
  Vcl.DataSetBinding;
{$ENDREGION}

type
  /// <summary>Managed record encapsulating ownership, wiring and release of a TFieldDataLink.
  ///   The Finalize operator frees the internal TFieldDataLink automatically, so a class with this record as a field
  ///   needs no separate FreeAndNil.</summary>
  TDBFieldLink = record
  strict private
    FDataLink: TFieldDataLink;
    { The adapter is made once and reused — making one on every access would have the interface reference point at a new
      object each time, out of step with references the caller kept. }
    FBinding: IFieldBinding;
    { Externally assigned binding (JSON, XML and so on). When assigned, it is used instead of the dataset adapter. }
    FExternal: IFieldBinding;
    { Bridge that turns changes of an external source back into the control's DataChange. }
    FObserver: IDataObserver;
    FOnDataChange: TNotifyEvent;
    FControl: TComponent;
    FWriter: TObject;   // Receives the control's ValueWriter (TValueWriter)
    FLimitSet: Integer; // Length set by TextLimit (0 = never set)
    function  GetBinding: IFieldBinding;
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    function  GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetDataSource(AValue: TDataSource);
  public
    class operator Initialize(out ADest: TDBFieldLink);
    class operator Finalize(var ADest: TDBFieldLink);

    /// <summary>Creates the internal TFieldDataLink and wires the control and events. Must be called once right after
    ///   inherited in the host control's constructor. Only classes that need ReadOnly/CanModify updates pass
    ///   AOnActiveChange; others omit it (nil).</summary>
    procedure Setup(AControl: TComponent; AOnDataChange, AOnUpdateData: TNotifyEvent;
      AOnActiveChange: TNotifyEvent = nil);
    /// <summary>Delegate to it as is from the host control's Notification override.
    ///   Cleans up the binding when the DataSource component is removed.</summary>
    procedure Notify(AComponent: TComponent; AOperation: TOperation);
    /// <summary>
    ///   Called by the control's <c>FinishEdit</c> — puts the value being edited into the field. Same as when losing
    ///   focus; does not save (<c>Post</c>) the record. If the field does not accept it, the exception goes out as is.
    /// </summary>
    procedure FinishEdit;
    /// <summary>Length to use as the input box's <c>MaxLength</c> — for a text field, that field's size.</summary>
    /// <param name="ANow">The box's current <c>MaxLength</c>. If not 0, the form or code set it, so it is returned as is.</param>
    /// <remarks>Text longer than the field is silently cut on save. So it stops at typing time.</remarks>
    function  TextLimit(ANow: Integer): Integer;
    /// <summary>Whether the field can accept the character. False for a letter typed into a numeric field.</summary>
    function  TakesChar(AChar: Char): Boolean;

    /// <summary>Field name to bind.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Currently bound field (runtime only). nil if not bound.</summary>
    property Field: TField read GetField;
    /// <summary>Direct access for when per-class logic such as DataChange/UpdateData/OnChange interception needs the rest
    ///   of the TFieldDataLink API such as Edit/Modified.</summary>
    property DataLink: TFieldDataLink read FDataLink;

    /// <summary>
    ///   The only path by which a control reaches data (<see cref="IFieldBinding"/>).
    /// </summary>
    /// <remarks>
    ///   Warning: controls must use only this instead of <c>Field</c>/<c>DataLink</c>. Then attaching JSON or XML
    ///   sources later does not touch the controls. <c>Field</c>/<c>DataLink</c> remain for existing app
    ///   compatibility and are not for controls to use.
    ///
    ///   <para>Now it returns an adapter wrapping <c>TFieldDataLink</c>. When a path that assigns a source directly
    ///   appears, this property returns another implementation then, and the control code stays as it is.</para>
    /// </remarks>
    property Binding: IFieldBinding read GetBinding;

    /// <summary>
    ///   Whether to make the control read-only — a user setting, not a property of the source.
    /// </summary>
    /// <remarks>
    ///   Warning: so it was not put in <see cref="IFieldBinding"/>. "Can this source be modified" is
    ///   <c>Binding.CanModify</c>, and this is "did the user lock this control". Putting both in one place would make
    ///   an odd contract that asks a JSON source "did the user lock it".
    /// </remarks>
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;

    /// <summary>
    ///   Attaches a source other than <c>TDataSet</c> directly (JSON, XML and so on).
    /// </summary>
    /// <param name="ABinding">Binding to use. <c>nil</c> returns to the dataset path.</param>
    /// <remarks>
    ///   Warning: control code does not change because of this. A control looks only at <see cref="Binding"/> and does
    ///   not know what is behind it — that is the point of this design.
    ///
    ///   <para>When set, <c>DataSource</c>/<c>DataField</c> are ignored. Do not mix the two.</para>
    /// </remarks>
    procedure SetExternalBinding(const ABinding: IFieldBinding);
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Base.Controls;
{$ENDREGION}

{$REGION 'TValueWriter'}

type
  PDBFieldLink = ^TDBFieldLink;

  { 컨트롤을 확정하거나 떠날 때 고친 값을 필드에 넣는다. 레코드의 메서드는 이벤트가 될 수 없어 따로 둔다 — 레코드는
    컨트롤의 필드라 자리가 바뀌지 않는다. }
  TValueWriter = class
  private
    FLink: PDBFieldLink;
  public
    procedure Write(ASender: TObject);
    { 되돌린 값은 고친 것이 아니다 — 필드의 값을 다시 보이고, 떠날 때 쓰지 않는다. 쓰면 손대지 않은 값을 OnValidate 가
      거부해 칸을 떠나지 못할 수 있다. }
    function Restore(AIsUndone: Boolean): Boolean;
    function Refused(out AReason: string): Boolean;
    function KeepTyped(AStep: Vcl.Base.Controls.TTypedTextStep): Boolean;
  end;

procedure TValueWriter.Write(ASender: TObject);
begin
  FLink^.FinishEdit;
end;

function TValueWriter.Restore(AIsUndone: Boolean): Boolean;
begin
  Result := Assigned(FLink^.DataLink.Field) and (AIsUndone or FLink^.DataLink.IsModified);
  if Result then
  begin
    FLink^.DataLink.Reset;
  end;
end;

function TValueWriter.Refused(out AReason: string): Boolean;
begin
  Result := FLink^.DataLink.Refused(AReason);
end;

function TValueWriter.KeepTyped(AStep: Vcl.Base.Controls.TTypedTextStep): Boolean;
begin
  var LLink := FLink^.DataLink;
  { 치다 만 글자는 IsModified 에 나타나지 않는다(날짜의 반쯤 친 달) — 고칠 수 있는 칸이면 있을 수 있다고 본다 }
  Result := Assigned(LLink.Field) and LLink.CanModify;
  case AStep of
    tyKeepBack: LLink.KeptBack := True;
    tyLetGo: LLink.KeptBack := False;
    tyDrop:
      if LLink.IsModified or (LLink.Editing and Assigned(LLink.OnCollect)) then
      begin
        LLink.Reset;
      end;
  end;
end;

{$ENDREGION}

{$REGION 'TDBFieldLink'}

class operator TDBFieldLink.Initialize(out ADest: TDBFieldLink);
begin
  ADest.FDataLink := nil;
  ADest.FBinding := nil;
  ADest.FExternal := nil;
  ADest.FObserver := nil;
  ADest.FOnDataChange := nil;
  ADest.FControl := nil;
  ADest.FWriter := nil;
  ADest.FLimitSet := 0;
end;

class operator TDBFieldLink.Finalize(var ADest: TDBFieldLink);
begin
  { 주의: 어댑터를 먼저 놓는다 — 링크를 참조하고 있으므로 순서가 뒤집히면 해제된 링크를
    가리킨 채 남는다(어댑터는 링크를 소유하지 않는다). }
  ADest.FBinding := nil;

  { 관측자를 먼저 뗀다 — 남겨 두면 사라진 컨트롤로 통지가 간다. }
  if (ADest.FExternal <> nil) and (ADest.FObserver <> nil) then
  begin
    ADest.FExternal.RemoveObserver(ADest.FObserver);
  end;

  ADest.FObserver := nil;
  ADest.FExternal := nil;
  FreeAndNil(ADest.FDataLink);
  FreeAndNil(ADest.FWriter);
end;

procedure TDBFieldLink.SetExternalBinding(const ABinding: IFieldBinding);
begin
  { 먼저 이전 소스에서 뗀다 — 남겨 두면 해제된 컨트롤로 통지가 간다. }
  if (FExternal <> nil) and (FObserver <> nil) then
  begin
    FExternal.RemoveObserver(FObserver);
  end;

  FExternal := ABinding;

  if FExternal = nil then
  begin
    FObserver := nil;

    Exit;
  end;

  { 주의: 여기가 비대칭을 없애는 지점이다. 데이터셋 경로는 TFieldDataLink 가 컨트롤의
    DataChange 를 부르고, 외부 경로는 이 관측자가 같은 핸들러를 부른다 — 컨트롤
    입장에서는 두 경로가 구분되지 않는다. }
  if FObserver = nil then
  begin
    FObserver := TNotifyObserver.Create(FControl, FOnDataChange);
  end;

  FExternal.AddObserver(FObserver);
end;

function TDBFieldLink.GetBinding: IFieldBinding;
begin
  { 외부 소스가 지정돼 있으면 그쪽이 이긴다. }
  if FExternal <> nil then
  begin
    Exit(FExternal);
  end;

  if (FBinding = nil) and (FDataLink <> nil) then
  begin
    FBinding := TDataSetFieldBinding.Create(FDataLink);
  end;

  Result := FBinding;
end;

function TDBFieldLink.GetDataField: string;
begin
  Result := FDataLink.FieldName;
end;

function TDBFieldLink.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

function TDBFieldLink.GetField: TField;
begin
  Result := FDataLink.Field;
end;

function TDBFieldLink.GetReadOnly: Boolean;
begin
  Result := (FDataLink <> nil) and FDataLink.ReadOnly;
end;

procedure TDBFieldLink.SetReadOnly(AValue: Boolean);
begin
  if FDataLink <> nil then
  begin
    FDataLink.ReadOnly := AValue;
  end;
end;

function TDBFieldLink.TextLimit(ANow: Integer): Integer;
begin
  Result := ANow;
  if (ANow <> FLimitSet) or (FExternal <> nil) or not Assigned(FControl) or (csDesigning in FControl.ComponentState) then
  begin
    Exit;
  end;

  var LField := Field;
  Result := if Assigned(LField) and (LField.DataType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar]) then
    LField.Size else 0;
  FLimitSet := Result;
end;

function TDBFieldLink.TakesChar(AChar: Char): Boolean;
begin
  Result := True;
  if (AChar >= #32) and (FExternal = nil) and (Field is TNumericField) then
  begin
    Result := (AChar < #128) and Field.IsValidChar(AnsiChar(AChar));
  end;
end;

procedure TDBFieldLink.FinishEdit;
begin
  var LBinding := Binding;
  if (LBinding <> nil) and LBinding.IsEditing then
  begin
    LBinding.CommitRecord;
  end;
end;

procedure TDBFieldLink.Notify(AComponent: TComponent; AOperation: TOperation);
begin
  if (AOperation = opRemove) and (FDataLink <> nil) and (AComponent = FDataLink.DataSource) then
  begin
    SetDataSource(nil);
  end;
end;

procedure TDBFieldLink.SetDataField(const AValue: string);
begin
  FDataLink.FieldName := AValue;
end;

procedure TDBFieldLink.SetDataSource(AValue: TDataSource);
begin
  FDataLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(FDataLink.Control);
  end;
end;

procedure TDBFieldLink.Setup(AControl: TComponent; AOnDataChange, AOnUpdateData: TNotifyEvent;
  AOnActiveChange: TNotifyEvent);
begin
  { 외부 소스 경로에서 같은 핸들러를 다시 부르기 위해 보관한다. }
  FControl := AControl;
  FOnDataChange := AOnDataChange;

  FDataLink := TFieldDataLink.Create;
  FDataLink.Control := AControl;
  FDataLink.OnDataChange := AOnDataChange;
  FDataLink.OnUpdateData := AOnUpdateData;
  FDataLink.OnActiveChange := AOnActiveChange;

  { 체크·콤보·라디오처럼 스스로 확정하지 않던 것도 델파이처럼 떠날 때 필드에 들어간다. 그러지 않으면 Post 할 때까지
    필드에는 앞의 값이 있다. }
  if AControl is Vcl.Base.Controls.TControl then
  begin
    var LWriter := TValueWriter.Create;
    LWriter.FLink := @Self;
    FWriter := LWriter;
    Vcl.Base.Controls.TControl(AControl).ValueWriter := LWriter.Write;
    Vcl.Base.Controls.TControl(AControl).ValueRestorer := LWriter.Restore;
    Vcl.Base.Controls.TControl(AControl).RefusalAsker := LWriter.Refused;
    Vcl.Base.Controls.TControl(AControl).TypedTextKeeper := LWriter.KeepTyped;
  end;
end;

{$ENDREGION}

end.
