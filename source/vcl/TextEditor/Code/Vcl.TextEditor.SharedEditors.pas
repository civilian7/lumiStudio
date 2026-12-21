{ TextEditor.SCSharedEditors — 버퍼 하나를 여러 편집기에서 함께 고치는 묶음.

  주의: <b>라이브러리의 <c>ChainEditor</c> 는 줄과 실행 취소 기록만 나눈다.</b> 그 위에서 앱이 손으로 해야 하던 일 —
  어느 편집기에서 고쳐도 한 번 오는 알림, 「수정됨」 맞추기, 상대 편집에 낡는 멀티 캐럿 지우기, 해제 차례 —
  을 이 클래스가 한 곳에서 맡는다. 같은 일을 앱마다 다시 짜면 해제 차례 하나를 놓쳐 해제 후 쓰기가 난다.

  주의: <b>편집기를 소유하지 않는다.</b> 편집기는 앱의 탭·폼이 만들고 푼다. 이 묶음은 해제 알림(<c>FreeNotification</c>)
  으로 편집기가 풀리는 것을 알아차려 명단에서 뺄 뿐이다 — 묶음과 편집기가 어느 차례로 풀려도 해제된 것을
  만지지 않는다.

  주의: <b>별 모양으로 묶는다.</b> 보기는 모두 <c>Primary</c> 에 곧바로 묶인다(보기에 보기를 묶지 않는다). }
unit Vcl.TextEditor.SharedEditors;

{$I Vcl.TextEditor.Defines.inc}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.TextEditor;
{$ENDREGION}

type
  /// <summary>묶음 사용 규칙을 어겼다(원본 없이 보기를 더함, 원본을 보기로 더함 등).</summary>
  ESharedEditorError = class(Exception);

  /// <summary>보기 명단이 어떻게 바뀌었나.</summary>
  TSharedViewAction = (
    svaAdded,
    svaRemoved
  );

  /// <summary>묶인 편집기 하나에서 글이 바뀌었다.</summary>
  /// <param name="ASender">묶음(<see cref="TSharedEditorGroup"/>).</param>
  /// <param name="AEditor">고친 편집기 — 원본일 수도 보기일 수도 있다.</param>
  TSharedEditorChangeEvent = procedure(ASender: TObject; AEditor: TCustomTextEditor) of object;

  /// <summary>보기 명단이 바뀌었다.</summary>
  /// <param name="ASender">묶음.</param>
  /// <param name="AEditor">더해지거나 빠진 보기 편집기. 주의: <c>svaRemoved</c> 는 그 편집기가 <b>풀리는 중</b>일 수 있다 —
  ///   <c>csDestroying in AEditor.ComponentState</c> 이면 사건 처리기를 걷는 것 말고는 만지지 않는다.</param>
  /// <param name="AAction">더해졌나 빠졌나.</param>
  TSharedViewEvent = procedure(ASender: TObject; AEditor: TCustomTextEditor; AAction: TSharedViewAction) of object;

  /// <summary>
  ///   버퍼(줄·실행 취소 기록) 하나를 여러 편집기에서 함께 고치게 묶는다. 원본(<see cref="Primary"/>)이 버퍼의
  ///   주인이고, 보기(<see cref="AddView"/>)는 원본에 <c>ChainEditor</c> 로 묶인다. 스크롤·캐럿·선택·접기·줄 바꿈은
  ///   편집기마다 따로다.
  /// </summary>
  /// <remarks>
  ///   <para>주의: 묶인 편집기의 <c>OnChange</c> 는 묶음이 쓴다 — 넣을 때 있던 처리기는 보관했다가 먼저 부르고, 뺄 때
  ///   (그 자리가 아직 묶음 것이면) 되돌린다. 넣은 뒤에 <c>OnChange</c> 를 덮으면 그 편집기의 알림이 끊긴다.
  ///   대신 <see cref="OnChanged"/> 를 쓴다.</para>
  ///   <para>상대 편집에 캐럿·선택·맨 위 줄·책갈피가 밀리는 것은 <c>TCustomTextEditor</c> 가 한다. 멀티 캐럿은 뷰 위치로만
  ///   있어 상대 편집에 낡으므로, 고친 편집기 말고 나머지의 멀티 캐럿을 이 묶음이 지운다.</para>
  ///   <para><b>한계</b> — ① 실행 취소 기록은 <b>하나를 나눈다</b>: 한쪽의 Ctrl+Z 가 상대가 친 것을 되돌릴 수 있다(VS Code·
  ///   옵시디언의 같은 문서 두 창과 같은 모델). ② 같은 줄 안에서 상대가 내 캐럿 <b>앞에</b> 글자를 넣으면 캐럿의 글자
  ///   자리는 밀리지 않는다(줄 알림에 글자 범위가 없다 — 책갈피와 같은 수준). ③ 접기를 켠 편집기끼리의 동작은
  ///   숨은 폼에서 판정할 수 없어 시험하지 않았다(육안 확인 대상).</para>
  ///   <para>묶음이 풀리면 남은 보기는 원본에서 떨어져 <b>자기 빈 버퍼</b>로 돌아간다. 보기를 감추거나 닫는 것은 앱의 몫이다.</para>
  /// </remarks>
  /// <example>
  ///   <code>
  ///   FGroup := TSharedEditorGroup.Create(nil);
  ///   FGroup.Primary := FSource;
  ///   FGroup.OnChanged := EditorsChanged;
  ///   FGroup.AddView(LViewEditor);
  ///   </code>
  /// </example>
  TSharedEditorGroup = class(TComponent)
  private
    type
      TEntry = record
        Editor: TCustomTextEditor;
        SavedOnChange: TNotifyEvent;
      end;
  private
    FPrimary: TEntry;
    FViews: TList<TEntry>;

    FOnChanged: TSharedEditorChangeEvent;
    FOnViewsChanged: TSharedViewEvent;
    procedure DetachView(const AIndex: Integer; const AEditorGoing: Boolean);
    procedure DoViewsChanged(const AEditor: TCustomTextEditor; const AAction: TSharedViewAction);
    procedure EditorChange(ASender: TObject);
    function  GetEditor(const AIndex: Integer): TCustomTextEditor;
    function  GetEditorCount: Integer;
    function  GetModified: Boolean;
    function  GetView(const AIndex: Integer): TCustomTextEditor;
    function  GetViewCount: Integer;
    procedure HookChange(var AEntry: TEntry);
    function  IsOurHandler(const AEditor: TCustomTextEditor): Boolean;
    procedure ReleasePrimary(const AEditorGoing: Boolean);
    function  SavedChangeOf(const AEditor: TCustomTextEditor): TNotifyEvent;
    procedure SetModified(const AValue: Boolean);
    procedure SetPrimary(const AValue: TCustomTextEditor);
    procedure UnhookChange(const AEntry: TEntry);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>빈 묶음을 만든다. 원본은 <see cref="Primary"/> 로 준다.</summary>
    /// <param name="AOwner">묶음의 주인(보통 원본 편집기를 가진 탭). nil 이면 부르는 쪽이 푼다.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>보기를 모두 원본에서 떼고(각자 빈 버퍼로 돌아간다) 편집기들의 <c>OnChange</c> 를 되돌린 뒤 푼다.
    ///   편집기는 풀지 않는다.</summary>
    destructor Destroy; override;

    /// <summary>편집기를 보기로 더한다 — 원본에 <c>ChainEditor</c> 로 묶고 <c>OnChange</c> 를 묶음으로 건다.</summary>
    /// <param name="AEditor">보기 편집기. 이미 이 묶음의 보기면 아무것도 하지 않는다. 묶기 전 자기 버퍼의 글은 버려진다.</param>
    /// <remarks>주의: 묶은 <b>뒤에</b> <c>OnChange</c> 를 건다 — 묶는 순간 편집기가 바뀜을 알려도 <see cref="OnChanged"/> 가 오지 않는다.
    ///   다른 원본에 이미 묶인 편집기는 넣지 않는다(라이브러리 단언에 걸린다). 성공하면 <see cref="OnViewsChanged"/> 가
    ///   <c>svaAdded</c> 로 온다.</remarks>
    /// <exception cref="ESharedEditorError">원본이 없거나, <c>AEditor</c> 가 nil 이거나 원본 자신일 때.</exception>
    procedure AddView(const AEditor: TCustomTextEditor);
    /// <summary>원본과 모든 보기에 같은 일을 한다 — 원본이 먼저, 그다음 보기를 더한 차례대로.</summary>
    /// <param name="AProc">편집기마다 부를 것. 그 안에서 보기를 빼도 된다(명단 사본을 돈다).</param>
    /// <remarks>줄 장식(여백 표시·블록 다시 훑기·설정)처럼 편집기마다 따로 든 것을 맞출 때 쓴다.</remarks>
    procedure ForEachEditor(const AProc: TProc<TCustomTextEditor>);
    /// <summary>보기에만 같은 일을 한다(원본은 빼고).</summary>
    /// <param name="AProc">보기마다 부를 것. 그 안에서 보기를 빼도 된다.</param>
    procedure ForEachView(const AProc: TProc<TCustomTextEditor>);
    /// <summary>편집기가 이 묶음에 들어 있나(원본 또는 보기).</summary>
    /// <param name="AEditor">찾을 편집기.</param>
    /// <returns>원본이거나 보기면 True.</returns>
    function  HasEditor(const AEditor: TCustomTextEditor): Boolean;
    /// <summary>보기 하나를 원본에서 떼고 명단에서 뺀다 — <c>OnChange</c> 를 되돌린 뒤 <c>RemoveChainedEditor</c>.</summary>
    /// <param name="AEditor">뗄 보기. 명단에 없으면 아무것도 하지 않는다.</param>
    /// <remarks>뗀 보기는 자기 빈 버퍼로 돌아간다. <see cref="OnViewsChanged"/> 가 <c>svaRemoved</c> 로 온다.
    ///   보기 편집기가 그냥 풀려도 해제 알림으로 같은 일이 저절로 일어난다.</remarks>
    procedure RemoveView(const AEditor: TCustomTextEditor);

    /// <summary>편집기 수(원본 포함). 원본이 없으면 0.</summary>
    property EditorCount: Integer read GetEditorCount;
    /// <summary>편집기 — 0 은 원본, 1 부터 보기.</summary>
    /// <param name="AIndex">0 ~ <see cref="EditorCount"/> - 1.</param>
    property Editors[const AIndex: Integer]: TCustomTextEditor read GetEditor;
    /// <summary>묶인 편집기 가운데 하나라도 「수정됨」인가. 쓰면 <b>모두</b>에 같은 값을 준다.</summary>
    /// <remarks>주의: 편집기의 <c>Modified</c> 는 편집기마다 따로다 — 한쪽에서 친 글은 실행 취소 알림으로 상대에게도 켜지지만,
    ///   저장 뒤 <c>Modified := False</c> 는 그 편집기에만 간다. 내릴 때는 이 프로퍼티로 내린다.</remarks>
    property Modified: Boolean read GetModified write SetModified;
    /// <summary>버퍼의 주인 편집기.</summary>
    /// <remarks>보기가 있는 채로 바꾸면 보기를 새 원본에 다시 묶는다(각자 새 원본의 글을 본다). nil 을 주면 보기를 모두
    ///   떼어 낸다. 원본 편집기가 풀리면 라이브러리가 보기를 먼저 떼어 두고, 묶음은 해제 알림으로 보기를 명단에서 뺀다
    ///   (<see cref="OnViewsChanged"/> 가 보기마다 <c>svaRemoved</c>).</remarks>
    property Primary: TCustomTextEditor read FPrimary.Editor write SetPrimary;
    /// <summary>보기 수(원본 빼고).</summary>
    property ViewCount: Integer read GetViewCount;
    /// <summary>보기 편집기 — 더한 차례.</summary>
    /// <param name="AIndex">0 ~ <see cref="ViewCount"/> - 1.</param>
    property Views[const AIndex: Integer]: TCustomTextEditor read GetView;

    /// <summary>묶인 어느 편집기에서 글이 바뀌었다 — 고친 편집기에서 <b>한 번</b> 온다.</summary>
    /// <remarks>주의: <c>TCustomTextEditor.OnChange</c> 는 고친 편집기만 쏜다. 묶음은 그것을 받아 나머지의 멀티 캐럿을 지운 뒤 이 사건을
    ///   부른다. 원본이 풀리는 중에는 오지 않는다.</remarks>
    property OnChanged: TSharedEditorChangeEvent read FOnChanged write FOnChanged;
    /// <summary>보기가 더해지거나 빠졌다 — 편집기마다 따로 든 줄 장식(여백 표시 등)을 걸고 걷는 자리.</summary>
    property OnViewsChanged: TSharedViewEvent read FOnViewsChanged write FOnViewsChanged;
  end;

resourcestring
  STextEditorSharedNoView = '보기로 더할 편집기가 없습니다.';
  STextEditorSharedNoPrimary = '원본 편집기(Primary)를 먼저 정해야 보기를 더할 수 있습니다.';
  STextEditorSharedPrimaryAsView = '원본 편집기를 자기 보기로 더할 수 없습니다.';
  STextEditorSharedViewAsPrimary = '이미 보기로 묶인 편집기를 원본으로 바꿀 수 없습니다. 먼저 RemoveView 로 빼십시오.';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TSharedEditorGroup'}

constructor TSharedEditorGroup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FViews := TList<TEntry>.Create;
end;

destructor TSharedEditorGroup.Destroy;
begin
  // 주의: 사건부터 끊는다 — 떼는 중에 앱의 처리기가 불리면 그 앱은 이미 풀리는 중일 수 있다.
  FOnChanged := nil;
  FOnViewsChanged := nil;

  if Assigned(FViews) then
  begin
    for var I := FViews.Count - 1 downto 0 do
    begin
      DetachView(I, False);
    end;
  end;

  ReleasePrimary(False);
  FreeAndNil(FViews);
  inherited Destroy;
end;

procedure TSharedEditorGroup.AddView(const AEditor: TCustomTextEditor);
begin
  if not Assigned(AEditor) then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedNoView));
  end;

  if not Assigned(FPrimary.Editor) then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedNoPrimary));
  end;

  if AEditor = FPrimary.Editor then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedPrimaryAsView));
  end;

  if HasEditor(AEditor) then
  begin
    Exit;
  end;

  var LEntry: TEntry;
  LEntry.Editor := AEditor;
  LEntry.SavedOnChange := nil;

  AEditor.ChainEditor(FPrimary.Editor);
  AEditor.FreeNotification(Self);
  // 주의: 묶은 <b>뒤에</b> 건다 — 묶는 순간의 알림이 앱에 「고쳤다」로 가지 않게.
  HookChange(LEntry);
  FViews.Add(LEntry);

  DoViewsChanged(AEditor, svaAdded);
end;

procedure TSharedEditorGroup.DetachView(const AIndex: Integer; const AEditorGoing: Boolean);
begin
  var LEntry := FViews[AIndex];
  FViews.Delete(AIndex);

  var LEditor := LEntry.Editor;

  if not AEditorGoing then
  begin
    LEditor.RemoveFreeNotification(Self);
    // 주의: 처리기를 먼저 되돌린다 — 떼는 순간 편집기가 바뀜을 알려도 묶음의 처리기를 타지 않게.
    UnhookChange(LEntry);

    // 주의: 원본이 이미 풀려 라이브러리가 떼어 둔 경우(Lines 가 달라졌다)에는 다시 떼지 않는다.
    if Assigned(FPrimary.Editor) and not (csDestroying in FPrimary.Editor.ComponentState) and
      (LEditor.Lines = FPrimary.Editor.Lines) then
    begin
      LEditor.RemoveChainedEditor;
    end;

  end;

  DoViewsChanged(LEditor, svaRemoved);
end;

procedure TSharedEditorGroup.DoViewsChanged(const AEditor: TCustomTextEditor; const AAction: TSharedViewAction);
begin
  if Assigned(FOnViewsChanged) then
  begin
    FOnViewsChanged(Self, AEditor, AAction);
  end;
end;

procedure TSharedEditorGroup.EditorChange(ASender: TObject);
begin
  if not (ASender is TCustomTextEditor) then
  begin
    Exit;
  end;

  var LEditor := TCustomTextEditor(ASender);
  var LSaved := SavedChangeOf(LEditor);

  if Assigned(LSaved) then
  begin
    LSaved(ASender);
  end;

  // 주의: 원본이나 이 편집기가 풀리는 중이면 라이브러리가 사슬을 떼며 바뀜을 알린다 — 그건 고친 것이 아니다.
  if not Assigned(FPrimary.Editor) or (csDestroying in FPrimary.Editor.ComponentState) or
    (csDestroying in LEditor.ComponentState) then
  begin
    Exit;
  end;

  ForEachEditor(
    procedure(AOther: TCustomTextEditor)
    begin
      if (AOther <> LEditor) and not (csDestroying in AOther.ComponentState) then
      begin
        AOther.ClearMultiCarets;
      end;
    end);

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self, LEditor);
  end;
end;

procedure TSharedEditorGroup.ForEachEditor(const AProc: TProc<TCustomTextEditor>);
begin
  if not Assigned(FPrimary.Editor) then
  begin
    Exit;
  end;

  AProc(FPrimary.Editor);
  ForEachView(AProc);
end;

procedure TSharedEditorGroup.ForEachView(const AProc: TProc<TCustomTextEditor>);
begin
  if not Assigned(FViews) then
  begin
    Exit;
  end;

  var LViews := FViews.ToArray;

  for var LEntry in LViews do
  begin
    // 주의: 앞선 호출이 이 보기를 뺐을 수 있다 — 아직 명단에 있는 것만.
    if HasEditor(LEntry.Editor) then
    begin
      AProc(LEntry.Editor);
    end;

  end;
end;

function TSharedEditorGroup.GetEditor(const AIndex: Integer): TCustomTextEditor;
begin
  if AIndex = 0 then
  begin
    Result := FPrimary.Editor;
  end
  else
  begin
    Result := FViews[AIndex - 1].Editor;
  end;
end;

function TSharedEditorGroup.GetEditorCount: Integer;
begin
  Result := 0;

  if Assigned(FPrimary.Editor) then
  begin
    Result := 1 + FViews.Count;
  end;
end;

function TSharedEditorGroup.GetModified: Boolean;
begin
  Result := False;

  if not Assigned(FPrimary.Editor) then
  begin
    Exit;
  end;

  Result := FPrimary.Editor.Modified;

  for var LEntry in FViews do
  begin
    Result := Result or LEntry.Editor.Modified;
  end;
end;

function TSharedEditorGroup.GetView(const AIndex: Integer): TCustomTextEditor;
begin
  Result := FViews[AIndex].Editor;
end;

function TSharedEditorGroup.GetViewCount: Integer;
begin
  Result := FViews.Count;
end;

function TSharedEditorGroup.HasEditor(const AEditor: TCustomTextEditor): Boolean;
begin
  Result := False;

  if not Assigned(AEditor) then
  begin
    Exit;
  end;

  if AEditor = FPrimary.Editor then
  begin
    Exit(True);
  end;

  for var LEntry in FViews do
  begin
    if LEntry.Editor = AEditor then
    begin
      Exit(True);
    end;

  end;
end;

procedure TSharedEditorGroup.HookChange(var AEntry: TEntry);
begin
  AEntry.SavedOnChange := AEntry.Editor.OnChange;
  AEntry.Editor.OnChange := EditorChange;
end;

function TSharedEditorGroup.IsOurHandler(const AEditor: TCustomTextEditor): Boolean;
begin
  var LHandler: TNotifyEvent := AEditor.OnChange;
  var LOurs: TNotifyEvent := EditorChange;
  Result := (TMethod(LHandler).Code = TMethod(LOurs).Code) and (TMethod(LHandler).Data = TMethod(LOurs).Data);
end;

procedure TSharedEditorGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if (AOperation <> opRemove) or not Assigned(FViews) then
  begin
    Exit;
  end;

  if AComponent = FPrimary.Editor then
  begin
    // 주의: 원본의 줄은 이미 풀렸다(소멸자 본문이 끝난 뒤의 알림이다). 보기는 라이브러리가 소멸자 첫머리에서 떼어 두었으니
    //   여기서는 명단만 비운다 — 원본의 Lines 를 읽지 않는다.
    for var I := FViews.Count - 1 downto 0 do
    begin
      var LEntry := FViews[I];
      FViews.Delete(I);

      if not (csDestroying in LEntry.Editor.ComponentState) then
      begin
        LEntry.Editor.RemoveFreeNotification(Self);
        UnhookChange(LEntry);
      end;

      DoViewsChanged(LEntry.Editor, svaRemoved);
    end;

    FPrimary.Editor := nil;
    FPrimary.SavedOnChange := nil;

    Exit;
  end;

  for var I := FViews.Count - 1 downto 0 do
  begin
    if FViews[I].Editor = AComponent then
    begin
      DetachView(I, True);
    end;

  end;
end;

procedure TSharedEditorGroup.ReleasePrimary(const AEditorGoing: Boolean);
begin
  if not Assigned(FPrimary.Editor) then
  begin
    Exit;
  end;

  if not AEditorGoing then
  begin
    FPrimary.Editor.RemoveFreeNotification(Self);
    UnhookChange(FPrimary);
  end;

  FPrimary.Editor := nil;
  FPrimary.SavedOnChange := nil;
end;

procedure TSharedEditorGroup.RemoveView(const AEditor: TCustomTextEditor);
begin
  for var I := FViews.Count - 1 downto 0 do
  begin
    if FViews[I].Editor = AEditor then
    begin
      DetachView(I, False);
    end;

  end;
end;

function TSharedEditorGroup.SavedChangeOf(const AEditor: TCustomTextEditor): TNotifyEvent;
begin
  Result := nil;

  if AEditor = FPrimary.Editor then
  begin
    Result := FPrimary.SavedOnChange;

    Exit;
  end;

  for var LEntry in FViews do
  begin
    if LEntry.Editor = AEditor then
    begin
      Result := LEntry.SavedOnChange;

      Exit;
    end;

  end;
end;

procedure TSharedEditorGroup.SetModified(const AValue: Boolean);
begin
  ForEachEditor(
    procedure(AEditor: TCustomTextEditor)
    begin
      AEditor.Modified := AValue;
    end);
end;

procedure TSharedEditorGroup.SetPrimary(const AValue: TCustomTextEditor);
begin
  if AValue = FPrimary.Editor then
  begin
    Exit;
  end;

  if Assigned(AValue) and HasEditor(AValue) then
  begin
    raise ESharedEditorError.Create(SRes(@STextEditorSharedViewAsPrimary));
  end;

  // 다시 묶을 보기 — 옛 원본에서 떼어 둔다.
  var LViews: TArray<TCustomTextEditor> := nil;

  for var I := FViews.Count - 1 downto 0 do
  begin
    LViews := [FViews[I].Editor] + LViews;
    DetachView(I, False);
  end;

  ReleasePrimary(False);

  if not Assigned(AValue) then
  begin
    Exit;
  end;

  FPrimary.Editor := AValue;
  AValue.FreeNotification(Self);
  HookChange(FPrimary);

  for var LView in LViews do
  begin
    AddView(LView);
  end;
end;

procedure TSharedEditorGroup.UnhookChange(const AEntry: TEntry);
begin
  // 주의: 자리가 아직 묶음 것일 때만 되돌린다 — 앱이 그새 다른 처리기를 걸었으면(또는 nil 로 끊었으면) 그대로 둔다.
  if IsOurHandler(AEntry.Editor) then
  begin
    AEntry.Editor.OnChange := AEntry.SavedOnChange;
  end;
end;

{$ENDREGION}

var
  SharedEditorsResStrings: array[0..3] of TResStringItem;

initialization
  SharedEditorsResStrings[0].Res := @STextEditorSharedNoView; SharedEditorsResStrings[0].Name := 'STextEditorSharedNoView';
  SharedEditorsResStrings[1].Res := @STextEditorSharedNoPrimary; SharedEditorsResStrings[1].Name := 'STextEditorSharedNoPrimary';
  SharedEditorsResStrings[2].Res := @STextEditorSharedPrimaryAsView; SharedEditorsResStrings[2].Name := 'STextEditorSharedPrimaryAsView';
  SharedEditorsResStrings[3].Res := @STextEditorSharedViewAsPrimary; SharedEditorsResStrings[3].Name := 'STextEditorSharedViewAsPrimary';
  SCRegisterResStrings('Vcl.TextEditor.SharedEditors', SharedEditorsResStrings);

finalization
  SCUnregisterResStrings(SharedEditorsResStrings);

end.
