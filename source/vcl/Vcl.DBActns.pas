/// <summary>
///   Dataset actions — first, prior, next, last, add, delete, edit, post, cancel, refresh, applying and canceling
///   cached changes, reverting one record or one change.
///   Delphi's TDataSetFirst … TDataSetRefresh are chosen with the single <see cref="TDataSetAction.Command"/>.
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
  /// <summary>Command of a dataset action. Its name is saved in form files, so add only at the end.</summary>
  /// <remarks>daFirst … daRefresh are in the same order as <c>TNavigateBtn</c>.</remarks>
  TDataSetCommand = (daNone, daFirst, daPrior, daNext, daLast, daInsert, daDelete, daEdit, daPost, daCancel, daRefresh,
    daApplyUpdates, daCancelUpdates, daRevertRecord, daUndoChange);

  /// <summary>
  ///   Action that moves through and edits a dataset. The target is the dataset of <see cref="DataSource"/>; when
  ///   left empty, it is the dataset of the focused data control (a control with a <c>DataSource</c> property).
  /// </summary>
  /// <remarks>
  ///   If focus is not in a data control and all data controls on the form look at one <c>TDataSource</c>, that one
  ///   is used. If there are two or more, the action is grayed out. Delete and commands that discard unsaved changes
  ///   act only on a fixed or focused target.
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
    /// <summary>Delete, cancel and revert discard what is being typed, so they do not commit it.</summary>
    function FinishesEditFirst: Boolean; override;
    /// <summary><see cref="DataSource"/>, or <c>Control</c> if none.</summary>
    function FixedTarget: TComponent; override;
    /// <summary>True for delete and for commands that discard unsaved changes.</summary>
    function NeedsChosenTarget: Boolean; override;
    /// <summary>Controls that look at the same <c>TDataSource</c> are one target.</summary>
    function SubjectOf(ATarget: TObject): TObject; override;
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TDataSetCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TDataSetCommand): string; static;
    /// <summary>Whether the command is possible in the dataset's current state. False if closed or nil.</summary>
    class function CanDo(ADataSet: TDataSet; ACommand: TDataSetCommand): Boolean; static;
    /// <summary>Creates an action and links it to a button or menu item.</summary>
    /// <param name="AClient">Who receives the action.</param>
    /// <param name="ADataSource">Target. If nil, that of the focused data control.</param>
    /// <param name="ACommand">Command.</param>
    class function Bind(AClient: TObject; ADataSource: TDataSource; ACommand: TDataSetCommand): TDataSetAction; static;
  published
    /// <summary>Command. Choosing it fills in caption, hint and icon when they are empty or default.</summary>
    property Command: TDataSetCommand read FCommand write SetCommand default daNone;
    /// <summary>Asks before delete, cancel all changes and revert record (on by default). Does not ask for a record being edited.</summary>
    property Confirm: Boolean read FConfirm write FConfirm default True;
    /// <summary>Data source of the dataset to apply to. When empty, that of the focused data control.</summary>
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
