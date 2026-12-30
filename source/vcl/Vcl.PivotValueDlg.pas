/// <summary>
///   Dialog corresponding to Excel's "Value Field Settings" dialog. Edits the display name, aggregation kind, value
///   display format and number format of a <see cref="TPivotField"/> placed in the value area.
///   Does no calculation or validation at all: moving between screen controls and field properties is all.
/// </summary>
unit Vcl.PivotValueDlg;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ComboBox,
  Vcl.DialogFooter,
  Vcl.Edit,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Panel,
  System.Pivot.Types;
{$ENDREGION}

type
  /// <summary>
  ///   Value field settings dialog form. Used only through the <see cref="EditPivotValueField"/> facade: the form class
  ///   itself is public, but callers use only the facade.
  /// </summary>
  TPivotValueDlgForm = class(TReadyDialog)
    FCboAggregate: TComboBox;
    FCboShowAs: TComboBox;
    FEdtCaption: TEdit;
    FEdtFormat: TEdit;
    FLblField: TLabel;
    FPnlContent: TPanel;
    lblCaption: TLabel;
    lblAggregate: TLabel;
    lblShowAs: TLabel;
    lblFormat: TLabel;
  private
    // Aggregation combo index ↔ TPivotAggregate conversion. When items grow, only these two functions need fixing.
    function  AggregateFromIndex(AIndex: Integer): TPivotAggregate;
    // Fills the display items of the two combos: the order must be the same as the *FromIndex/IndexFrom* mapping.
    procedure FillCombos;
    function  IndexFromAggregate(AAggregate: TPivotAggregate): Integer;
    function  IndexFromShowAs(AShowAs: TPivotShowAs): Integer;
    // Value display format combo index ↔ TPivotShowAs conversion.
    function  ShowAsFromIndex(AIndex: Integer): TPivotShowAs;
  protected
    { the controls are there from here on: the form file is read in the constructor }
    procedure CreateControls; override;
  public
    /// <summary>Reflects the field's current settings into the screen controls.</summary>
    /// <param name="AField">Field to read.</param>
    procedure LoadFrom(AField: TPivotField);
    /// <summary>Writes the screen control values back to the field. Called only when OK is pressed.</summary>
    /// <param name="AField">Field to write.</param>
    procedure SaveTo(AField: TPivotField);
  end;

/// <summary>Shows the value field settings dialog.</summary>
/// <param name="AField">
///   Field to edit. If <c>nil</c>, returns <c>False</c> without showing the dialog.
///   Pressing OK updates this object directly: unchanged on cancel.
/// </param>
/// <param name="AAggregateChanged">
///   <c>True</c> if after OK <see cref="TPivotField.Aggregate"/> actually changed.
///   A changed aggregation kind requires rebuilding the cube, so the caller decides by this value whether to request
///   <c>pukCube</c> or <c>pukLayout</c>.
/// </param>
/// <returns><c>True</c> if the user pressed OK.</returns>
/// <remarks>
///   The original brief was <c>function EditPivotValueField(AField: TPivotField): Boolean;</c>, but
///   <c>out AAggregateChanged</c> was added because the caller (<c>TPivotFieldList</c>) must know whether the
///   aggregation kind changed to tell <c>pukCube</c>/<c>pukLayout</c> apart exactly.
/// </remarks>
function EditPivotValueField(AField: TPivotField; out AAggregateChanged: Boolean): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.ControlEvents;   { SLang — UI 캡션 지역화(A 경로) }
{$ENDREGION}

{$R *.form}

function EditPivotValueField(AField: TPivotField; out AAggregateChanged: Boolean): Boolean;
begin
  AAggregateChanged := False;

  if not Assigned(AField) then
  begin
    Result := False;
    Exit;
  end;

  var LDlg := TPivotValueDlgForm.Create(nil);
  try
    LDlg.LoadFrom(AField);
    Result := LDlg.ShowModal = mrOk;
    if Result then
    begin
      var LOldAggregate := AField.Aggregate;
      LDlg.SaveTo(AField);
      AAggregateChanged := AField.Aggregate <> LOldAggregate;
    end;
  finally
    LDlg.Free;
  end;
end;

{$REGION 'TPivotValueDlgForm'}
procedure TPivotValueDlgForm.CreateControls;
begin
  inherited;

  { 콘텐츠 여백은 .dfm 의 FPnlContent 가 직접 관리 — 기본 ContentPadding 과 이중으로
    겹치지 않도록 0으로 비운다(Vcl.InputBox/Vcl.CronBuilderDialog 와 같은 관례). }
  ContentPadding := 0;
  FPnlContent.Parent := ContentPanel;

  var LFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  LFooter.Parent := ContentPanel;
  LFooter.OnClick := MapEvent(LFooter,
    procedure(AButton: TDialogButton)
    begin
      case AButton of
        dbOK:
          begin
            ModalResult := mrOk;
          end;
        dbCancel:
          begin
            ModalResult := mrCancel;
          end;
      end;
    end);

  FillCombos;
end;

function TPivotValueDlgForm.AggregateFromIndex(AIndex: Integer): TPivotAggregate;
begin
  case AIndex of
    0:
      begin
        Result := pvgSum;
      end;
    1:
      begin
        Result := pvgCount;
      end;
    2:
      begin
        Result := pvgAverage;
      end;
    3:
      begin
        Result := pvgMin;
      end;
    4:
      begin
        Result := pvgMax;
      end;
  else
    begin
      Result := pvgSum;
    end;
  end;
end;

procedure TPivotValueDlgForm.FillCombos;
begin
  FCboAggregate.ClearItems;
  FCboAggregate.AddItem(SLang('pivot.agg.sum'), '');
  FCboAggregate.AddItem(SLang('pivot.agg.count'), '');
  FCboAggregate.AddItem(SLang('pivot.agg.avg'), '');
  FCboAggregate.AddItem(SLang('pivot.agg.min'), '');
  FCboAggregate.AddItem(SLang('pivot.agg.max'), '');

  FCboShowAs.ClearItems;
  FCboShowAs.AddItem(SLang('pivot.showas.none'), '');
  FCboShowAs.AddItem(SLang('pivot.showas.pct.grand'), '');
  FCboShowAs.AddItem(SLang('pivot.showas.pct.row'), '');
  FCboShowAs.AddItem(SLang('pivot.showas.pct.col'), '');
  FCboShowAs.AddItem(SLang('pivot.showas.running'), '');
  FCboShowAs.AddItem(SLang('pivot.showas.rank'), '');
end;

function TPivotValueDlgForm.IndexFromAggregate(AAggregate: TPivotAggregate): Integer;
begin
  case AAggregate of
    pvgSum:
      begin
        Result := 0;
      end;
    pvgCount:
      begin
        Result := 1;
      end;
    pvgAverage:
      begin
        Result := 2;
      end;
    pvgMin:
      begin
        Result := 3;
      end;
    pvgMax:
      begin
        Result := 4;
      end;
  else
    begin
      Result := 0;
    end;
  end;
end;

function TPivotValueDlgForm.IndexFromShowAs(AShowAs: TPivotShowAs): Integer;
begin
  case AShowAs of
    psNormal:
      begin
        Result := 0;
      end;
    psPercentOfGrandTotal:
      begin
        Result := 1;
      end;
    psPercentOfRowTotal:
      begin
        Result := 2;
      end;
    psPercentOfColumnTotal:
      begin
        Result := 3;
      end;
    psRunningTotal:
      begin
        Result := 4;
      end;
    psRank:
      begin
        Result := 5;
      end;
  else
    begin
      Result := 0;
    end;
  end;
end;

procedure TPivotValueDlgForm.LoadFrom(AField: TPivotField);
begin
  FLblField.Caption := SLang('pivot.valuedlg.sourcefield') + ' ' + AField.FieldName;
  FEdtCaption.Text := AField.Caption;
  FCboAggregate.ItemIndex := IndexFromAggregate(AField.Aggregate);
  FCboShowAs.ItemIndex := IndexFromShowAs(AField.ShowAs);
  FEdtFormat.Text := AField.DisplayFormat;
end;

procedure TPivotValueDlgForm.SaveTo(AField: TPivotField);
begin
  { 비워 두면 자동(DisplayCaption 이 FieldName 폴백) — 지운 경우도 그대로 빈 문자열 저장. }
  AField.Caption := FEdtCaption.Text.Trim;
  AField.Aggregate := AggregateFromIndex(FCboAggregate.ItemIndex);
  AField.ShowAs := ShowAsFromIndex(FCboShowAs.ItemIndex);
  { 숫자 서식은 자유 입력 — 검증하지 않는다. 잘못된 서식은 그리드가 셀 단위로 폴백한다. }
  AField.DisplayFormat := FEdtFormat.Text;
end;

function TPivotValueDlgForm.ShowAsFromIndex(AIndex: Integer): TPivotShowAs;
begin
  case AIndex of
    0:
      begin
        Result := psNormal;
      end;
    1:
      begin
        Result := psPercentOfGrandTotal;
      end;
    2:
      begin
        Result := psPercentOfRowTotal;
      end;
    3:
      begin
        Result := psPercentOfColumnTotal;
      end;
    4:
      begin
        Result := psRunningTotal;
      end;
    5:
      begin
        Result := psRank;
      end;
  else
    begin
      Result := psNormal;
    end;
  end;
end;
{$ENDREGION}

end.
