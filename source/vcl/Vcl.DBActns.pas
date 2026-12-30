/// <summary>
///   데이터셋 액션 — 처음·이전·다음·끝, 추가·삭제·편집·저장·취소, 새로 고침, 모아 둔 변경의 저장과 취소, 한 레코드·한 변경 되돌리기.
///   델파이의 TDataSetFirst … TDataSetRefresh 를 <see cref="TDataSetAction.Command"/> 하나로 고른다.
/// </summary>
unit Vcl.DBActns;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Data.DB,
  Vcl.WinControls,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>데이터셋 액션의 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  /// <remarks>daFirst … daRefresh 는 <c>TNavigateBtn</c> 과 같은 차례다.</remarks>
  TDataSetCommand = (daNone, daFirst, daPrior, daNext, daLast, daInsert, daDelete, daEdit, daPost, daCancel, daRefresh,
    daApplyUpdates, daCancelUpdates, daRevertRecord, daUndoChange);

  /// <summary>
  ///   데이터셋을 옮겨 다니고 고치는 액션. 대상은 <see cref="DataSource"/> 의 데이터셋이고, 비워 두면 포커스를 가진 데이터
  ///   컨트롤(<c>DataSource</c> 속성이 있는 컨트롤)의 데이터셋이다.
  /// </summary>
  /// <remarks>
  ///   포커스가 데이터 컨트롤에 없으면, 폼의 데이터 컨트롤이 모두 한 <c>TDataSource</c> 를 볼 때 그것을 쓴다. 둘 이상이면
  ///   흐려진다. 삭제와, 저장하지 않은 변경을 버리는 명령은 고정했거나 포커스가 있는 쪽에만 한다.
  /// </remarks>
  TDataSetAction = class(TControlAction)
  private
    FCommand: TDataSetCommand;
    FConfirm: Boolean;
    FDataSource: TDataSource;
    procedure SetCommand(AValue: TDataSetCommand);
    procedure SetDataSource(AValue: TDataSource);
    function SourceOf(ATarget: TObject): TDataSource;
    function DataSetOf(ATarget: TObject): TDataSet;
  protected
    function TargetClass: TControlClass; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>삭제와 취소, 되돌리기는 치던 것을 버리므로 확정하지 않는다.</summary>
    function FinishesEditFirst: Boolean; override;
    /// <summary><see cref="DataSource"/>, 없으면 <c>Control</c>.</summary>
    function FixedTarget: TComponent; override;
    /// <summary>삭제와, 저장하지 않은 변경을 버리는 명령은 True.</summary>
    function NeedsChosenTarget: Boolean; override;
    /// <summary>같은 <c>TDataSource</c> 를 보는 컨트롤은 대상 하나다.</summary>
    function SubjectOf(ATarget: TObject): TObject; override;
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TDataSetCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TDataSetCommand): string; static;
    /// <summary>데이터셋의 지금 상태에서 할 수 있는 명령인가. 닫혔거나 nil 이면 False.</summary>
    class function CanDo(ADataSet: TDataSet; ACommand: TDataSetCommand): Boolean; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    /// <param name="AClient">액션을 받을 쪽.</param>
    /// <param name="ADataSource">대상. nil 이면 포커스를 가진 데이터 컨트롤의 것.</param>
    /// <param name="ACommand">명령.</param>
    class function Bind(AClient: TObject; ADataSource: TDataSource; ACommand: TDataSetCommand): TDataSetAction; static;
  published
    /// <summary>명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TDataSetCommand read FCommand write SetCommand default daNone;
    /// <summary>삭제, 변경 모두 취소, 레코드 되돌리기를 하기 전에 묻는다(기본 켬). 편집 중인 레코드는 묻지 않는다.</summary>
    property Confirm: Boolean read FConfirm write FConfirm default True;
    /// <summary>적용할 데이터셋의 데이터 소스. 비워 두면 포커스를 가진 데이터 컨트롤의 것이다.</summary>
    property DataSource: TDataSource read FDataSource write SetDataSource;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  Vcl.TaskDialog,
  System.Lang;
{$ENDREGION}

class function TDataSetAction.CommandCaption(ACommand: TDataSetCommand): string;
begin
  case ACommand of
    daFirst: Result := SLangDef('action.dataset.first', '처음 레코드');
    daPrior: Result := SLangDef('action.dataset.prior', '이전 레코드');
    daNext: Result := SLangDef('action.dataset.next', '다음 레코드');
    daLast: Result := SLangDef('action.dataset.last', '마지막 레코드');
    daInsert: Result := SLangDef('action.dataset.insert', '추가');
    daDelete: Result := SLangDef('action.dataset.delete', '삭제');
    daEdit: Result := SLangDef('action.dataset.edit', '편집');
    daPost: Result := SLangDef('action.dataset.post', '저장');
    daCancel: Result := SLangDef('action.dataset.cancel', '취소');
    daRefresh: Result := SLangDef('action.dataset.refresh', '새로 고침');
    daApplyUpdates: Result := SLangDef('action.dataset.applyupdates', '변경 모두 저장');
    daCancelUpdates: Result := SLangDef('action.dataset.cancelupdates', '변경 모두 취소');
    daRevertRecord: Result := SLangDef('action.dataset.revertrecord', '레코드 되돌리기');
    daUndoChange: Result := SLangDef('action.dataset.undochange', '마지막 변경 취소');
  else
    Result := '';
  end;
end;

class function TDataSetAction.CommandIcon(ACommand: TDataSetCommand): string;
const
  Icons: array[TDataSetCommand] of string = ('', 'first', 'prev', 'next', 'last', 'add', 'trash', 'pen', 'check', 'close',
    'refresh', 'save-all', 'undo', 'undo', 'undo');
begin
  Result := Icons[ACommand];
end;

class function TDataSetAction.CanDo(ADataSet: TDataSet; ACommand: TDataSetCommand): Boolean;
begin
  if (ADataSet = nil) or not ADataSet.Active then
    Exit(False);
  var Editing := ADataSet.State in dsEditModes;
  var Updates: IPendingUpdates;
  var Records: IRecordUpdates;
  case ACommand of
    daFirst, daPrior: Result := not ADataSet.Bof;
    daNext, daLast: Result := not ADataSet.Eof;
    daInsert: Result := ADataSet.CanModify;
    daDelete: Result := ADataSet.CanModify and not ADataSet.IsEmpty;
    daEdit: Result := ADataSet.CanModify and not Editing and not ADataSet.IsEmpty;
    daPost, daCancel: Result := Editing;
    daRefresh: Result := not Editing;
    { the record being typed is a change too }
    daApplyUpdates: Result := Supports(ADataSet, IPendingUpdates, Updates) and Updates.CanSaveUpdates and
      (Editing or Updates.HasUpdates);
    daCancelUpdates: Result := Supports(ADataSet, IPendingUpdates, Updates) and Updates.HasUpdates;
    daRevertRecord: Result := Supports(ADataSet, IRecordUpdates, Records) and Records.CanRevertRecord;
    daUndoChange: Result := Supports(ADataSet, IRecordUpdates, Records) and Records.CanUndoChange;
  else
    Result := False;
  end;
end;

constructor TDataSetAction.Create(AOwner: TComponent);
begin
  inherited;
  FConfirm := True;
end;

function TDataSetAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

procedure TDataSetAction.SetCommand(AValue: TDataSetCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

procedure TDataSetAction.SetDataSource(AValue: TDataSource);
begin
  if FDataSource = AValue then
    Exit;
  if Assigned(FDataSource) then
    FDataSource.RemoveFreeNotification(Self);
  FDataSource := AValue;
  if Assigned(FDataSource) then
    FDataSource.FreeNotification(Self);
end;

procedure TDataSetAction.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FDataSource) then
    FDataSource := nil;
end;

function TDataSetAction.SourceOf(ATarget: TObject): TDataSource;
begin
  if Assigned(FDataSource) then
    Exit(FDataSource);
  if ATarget is TDataSource then
    Exit(TDataSource(ATarget));
  Result := nil;
  var Control := ResolveTarget(ATarget);
  if Control = nil then
    Exit;
  var Info := GetPropInfo(Control, 'DataSource');
  if Assigned(Info) and (Info^.PropType^.Kind = tkClass) then
  begin
    var Source := GetObjectProp(Control, Info);
    if Source is TDataSource then
      Result := TDataSource(Source);
  end;
end;

function TDataSetAction.DataSetOf(ATarget: TObject): TDataSet;
begin
  var Source := SourceOf(ATarget);
  Result := if Assigned(Source) then Source.DataSet else nil;
end;

function TDataSetAction.FinishesEditFirst: Boolean;
begin
  Result := inherited FinishesEditFirst and not (FCommand in [daDelete, daCancel, daCancelUpdates, daRevertRecord,
    daUndoChange]);
end;

function TDataSetAction.FixedTarget: TComponent;
begin
  Result := FDataSource;
  if Result = nil then
    Result := inherited FixedTarget;
end;

function TDataSetAction.NeedsChosenTarget: Boolean;
begin
  Result := FCommand in [daDelete, daCancelUpdates, daRevertRecord, daUndoChange];
end;

function TDataSetAction.SubjectOf(ATarget: TObject): TObject;
begin
  Result := SourceOf(ATarget);
end;

function TDataSetAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> daNone) and Assigned(SourceOf(Target));
end;

procedure TDataSetAction.UpdateTarget(Target: TObject);
begin
  Enabled := CanDo(DataSetOf(Target), FCommand);
end;

procedure TDataSetAction.ExecuteTarget(Target: TObject);
begin
  var DataSet := DataSetOf(Target);
  { the state may have changed since the last update }
  if not CanDo(DataSet, FCommand) then
    Exit;
  if FConfirm then
    case FCommand of
      daDelete:
        if not ConfirmDanger(SLangDef('nav.delete.confirm', '이 레코드를 지울까요?')) then
          Exit;
      daCancelUpdates:
        if not ConfirmDanger(SLangDef('action.dataset.cancelupdates.confirm', '저장하지 않은 변경을 모두 버릴까요?')) then
          Exit;
      daRevertRecord:
        if not (DataSet.State in dsEditModes) and
          not ConfirmDanger(SLangDef('action.dataset.revertrecord.confirm', '이 레코드의 저장하지 않은 변경을 버릴까요?')) then
          Exit;
    end;
  case FCommand of
    daFirst: DataSet.First;
    daPrior: DataSet.Prior;
    daNext: DataSet.Next;
    daLast: DataSet.Last;
    daInsert: DataSet.Insert;
    daDelete: DataSet.Delete;
    daEdit: DataSet.Edit;
    daPost: DataSet.Post;
    daCancel: DataSet.Cancel;
    daRefresh: DataSet.Refresh;
    daApplyUpdates:
      begin
        DataSet.CheckBrowseMode;
        (DataSet as IPendingUpdates).SaveUpdates;
      end;
    daCancelUpdates: (DataSet as IPendingUpdates).DropUpdates;
    daRevertRecord: (DataSet as IRecordUpdates).RevertRecord;
    daUndoChange: (DataSet as IRecordUpdates).UndoChange;
  end;
end;

class function TDataSetAction.Bind(AClient: TObject; ADataSource: TDataSource; ACommand: TDataSetCommand): TDataSetAction;
begin
  Result := TDataSetAction.Create(ActionOwner(AClient, ADataSource));
  Result.DataSource := ADataSource;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
