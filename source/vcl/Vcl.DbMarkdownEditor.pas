/// <summary>
///   DB-bound markdown editor — links the markdown being edited with a string or memo field both ways.
/// </summary>
/// <remarks>
///   Same contract as <c>Vcl.DataControls</c>: link to a dataset with <c>DataSource</c> and <c>DataField</c>, or to
///   another source with <c>BindTo</c>.
/// </remarks>
unit Vcl.DbMarkdownEditor;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Data.DB,
  Vcl.MarkdownEditor,
  System.DataBinding,
  Vcl.DbFieldLink;
{$ENDREGION}

type
  /// <summary>
  ///   Markdown editor. Links <c>Markdown</c> with a string or memo field both ways. NULL is an empty document.
  /// </summary>
  /// <remarks>
  ///   <para>Warning: the editor is a web page, so what the user types arrives a bit late (debounced). Before
  ///   committing the record, collect the remaining text with <c>FlushPendingChanges</c> — it does so itself when
  ///   losing focus and when writing to the field.</para>
  ///   <para>Warning: if the field's text equals the text being edited (including differing only in line break
  ///   notation), it is not reloaded. Reloading would lose the cursor position, undo history and typing not yet
  ///   received.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBMarkdownEditor = class(TMarkdownEditor)
  strict private
    FLink: TDBFieldLink;
    procedure DataChange(ASender: TObject);
    function  GetDataField: string;
    function  GetDataSource: TDataSource;
    function  GetField: TField;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure Collect(ASender: TObject);
    procedure UpdateData(ASender: TObject);
  protected
    procedure DoChange; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Commits what was being typed as a value (without OnExit). See
/// <see cref="TControl.FinishEdit"/>.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>Links to a non-dataset source (JSON, XML and so on). Reads the value once right after attaching.</summary>
    /// <param name="ABinding">Binding pointing at one field.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>Connected field. nil if not connected.</summary>
    property Field: TField read GetField;
  published
    /// <summary>Name of the string or memo field to link.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>Data source to link.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;

implementation

{$REGION 'TDBMarkdownEditor'}

{ 줄바꿈 표기를 LF 로 맞춘다 — 편집기는 편집된 뒤로 늘 LF 를 돌려주고, 필드에는 CRLF 가 들어 있을 수 있다. }
function NormalizeBreaks(const AText: string): string;
begin
  Result := AText.Replace(#13#10, #10).Replace(#13, #10);
end;

constructor TDBMarkdownEditor.Create(AOwner: TComponent);
begin
  inherited;

  FLink.Setup(Self, DataChange, UpdateData);
  FLink.DataLink.OnCollect := Collect;
end;

procedure TDBMarkdownEditor.BindTo(const ABinding: IFieldBinding);
begin
  FLink.SetExternalBinding(ABinding);

  // 붙인 직후 한 번은 직접 읽어 온다 — 관측자는 그 뒤의 변화만 알린다.
  DataChange(Self);
end;

procedure TDBMarkdownEditor.DataChange(ASender: TObject);
begin
  var LText := '';
  if FLink.Binding.IsBound and not FLink.Binding.IsNull then
  begin
    LText := FLink.Binding.GetText;
  end;

  { 주의: 같은 글이면 싣지 않는다. Markdown 대입은 같은 값이어도 페이지에 문서를 다시 밀어 넣어, 치고 있던 글과
    커서·실행 취소 이력을 지운다. 이 통지는 자기가 쓴 값이 되돌아올 때(Post 직후)에도 온다. }
  if NormalizeBreaks(LText) = NormalizeBreaks(Markdown) then
  begin
    Exit;
  end;

  // 코드로 넣는 값은 OnChange 를 내지 않는다 — 적재가 편집으로 잡히지 않는다.
  Markdown := LText;
end;

procedure TDBMarkdownEditor.DoChange;
begin
  inherited DoChange;

  if FLink.Binding.IsBound then
  begin
    if FLink.Binding.BeginEdit then
    begin
      FLink.Binding.MarkModified;
    end
    else
    begin
      // 편집할 수 없는 레코드다 — 저장되지 않을 글을 화면에 남기지 않는다.
      DataChange(Self);
    end;
  end;
end;

function TDBMarkdownEditor.FinishEdit: Boolean;
begin
  if FLink.Binding.IsBound then
  begin
    FlushPendingChanges;
  end;

  Result := inherited FinishEdit;
  FLink.FinishEdit;
end;

procedure TDBMarkdownEditor.DoExit;
begin
  if FLink.Binding.IsBound then
  begin
    // 아직 넘어오지 않은 타이핑을 거둔다 — 거둔 글이 있으면 DoChange 가 편집 상태를 연다.
    FlushPendingChanges;

    if FLink.Binding.IsEditing then
    begin
      try
        FLink.Binding.CommitRecord;
      except
        SetFocus;
        raise;
      end;
    end;
  end;

  inherited DoExit;
end;

function TDBMarkdownEditor.GetDataField: string;
begin
  Result := FLink.DataField;
end;

function TDBMarkdownEditor.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

function TDBMarkdownEditor.GetField: TField;
begin
  Result := FLink.Field;
end;

procedure TDBMarkdownEditor.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  FLink.Notify(AComponent, AOperation);
end;

procedure TDBMarkdownEditor.SetDataField(const AValue: string);
begin
  FLink.DataField := AValue;
end;

procedure TDBMarkdownEditor.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;
end;

procedure TDBMarkdownEditor.Collect(ASender: TObject);
begin
  { 페이지는 친 글을 모아서 보낸다. 편집 중인 레코드를 떠나지 않고 저장하면 아직 바뀐 것을 모른다 }
  if Focused then
  begin
    FlushPendingChanges;
  end;
end;

procedure TDBMarkdownEditor.UpdateData(ASender: TObject);
begin
  { 주의: 필드에 쓰기 직전에 남은 타이핑을 거둔다. 거두지 않으면 마지막 몇 글자가 빠진 채 저장된다. }
  FlushPendingChanges;

  if Markdown = '' then
  begin
    FLink.Binding.Clear;
  end
  else
  begin
    FLink.Binding.SetText(Markdown);
  end;
end;

{$ENDREGION}

end.
