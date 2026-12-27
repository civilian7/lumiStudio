/// <summary>
///   DB 연동 마크다운 편집기 — 편집 중인 마크다운을 문자열·메모 필드와 양방향으로 잇는다.
/// </summary>
/// <remarks>
///   <c>Vcl.DataControls</c> 와 같은 계약이다: <c>DataSource</c>·<c>DataField</c> 로 데이터셋에 잇거나 <c>BindTo</c> 로 다른 소스에 잇는다.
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
  ///   마크다운 편집기. <c>Markdown</c> 을 문자열·메모 필드와 양방향으로 잇는다. NULL 은 빈 문서.
  /// </summary>
  /// <remarks>
  ///   <para>주의: 편집기는 웹 페이지라 사용자가 친 글이 조금 늦게(디바운스) 넘어온다. 레코드를 확정하기 전에
  ///   <c>FlushPendingChanges</c> 로 남은 글을 거둔다 — 포커스를 떠날 때와 필드에 쓸 때 스스로 한다.</para>
  ///   <para>주의: 필드의 글이 지금 편집 중인 글과 같으면(줄바꿈 표기만 다른 경우 포함) 다시 싣지 않는다.
  ///   다시 실으면 커서 위치·실행 취소 이력·아직 넘어오지 않은 타이핑이 사라진다.</para>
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
    /// <summary>치던 것을 값으로 확정한다(OnExit 없이). <see cref="TControl.FinishEdit"/> 참조.</summary>
    function FinishEdit: Boolean; override;
    /// <summary>컨트롤을 만들고 데이터 연결을 준비한다.</summary>
    /// <param name="AOwner">소유자.</param>
    constructor Create(AOwner: TComponent); override;

    /// <summary>데이터셋이 아닌 소스(JSON·XML 등)에 잇는다. 붙인 직후 값을 한 번 읽어 온다.</summary>
    /// <param name="ABinding">필드 하나를 가리키는 바인딩.</param>
    procedure BindTo(const ABinding: IFieldBinding);

    /// <summary>연결된 필드. 연결되지 않았으면 nil.</summary>
    property Field: TField read GetField;
  published
    /// <summary>이을 문자열·메모 필드 이름.</summary>
    property DataField: string read GetDataField write SetDataField;
    /// <summary>이을 데이터 소스.</summary>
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
