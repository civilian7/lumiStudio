/// <summary>
///   The MDI "more windows" dialog: picks a child window that did not fit in the window menu list (Windows Select
///   Window).
/// </summary>
unit Vcl.MdiWindows;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.ListBox,
  Vcl.DialogFooter,
  Vcl.Forms,
  Vcl.Mdi;
{$ENDREGION}

type
  /// <summary>Lists all open child windows and lets one be picked.</summary>
  TMdiWindowsDialog = class(TDialog)
  private
    FList: TListBox;
    FFooter: TDialogFooter;
    FFrames: TArray<TMdiChildFrame>;
    FActive: TMdiChildFrame;
    procedure DoFooterClick(AButton: TDialogButton);
    procedure DoListDblClick(ASender: TObject; AIndex: Integer);
    function  GetChosen: TMdiChildFrame;
  protected
    procedure CreateControls; override;
    procedure DoStartUp; override;
    procedure InitializeNewForm; override;
  public
    constructor CreateFor(AClient: TMdiClient); reintroduce;

    /// <summary>Window picked in the list. nil if none picked.</summary>
    property Chosen: TMdiChildFrame read GetChosen;
    property List: TListBox read FList;
  end;

/// <summary>Shows the dialog to pick one child window. nil if canceled.</summary>
function SelectMdiWindow(AClient: TMdiClient): TMdiChildFrame;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

function SelectMdiWindow(AClient: TMdiClient): TMdiChildFrame;
begin
  Result := nil;

  var Dialog := TMdiWindowsDialog.CreateFor(AClient);
  try
    if Dialog.ShowModal = mrOk then
      Result := Dialog.Chosen;
  finally
    Dialog.Free;
  end;
end;

{$REGION 'TMdiWindowsDialog'}

constructor TMdiWindowsDialog.CreateFor(AClient: TMdiClient);
begin
  { 주의: CreateControls 보다 먼저 — 그 안에서 목록을 채운다 }
  FFrames := AClient.Listed;
  FActive := AClient.ActiveFrame;

  inherited CreateNew(Application);

  var Title := SLangDef('mdi.select_window', '창 선택');
  Caption := Title;
  SetTitle(Title);
  ApplyFormTheme;
end;

procedure TMdiWindowsDialog.InitializeNewForm;
begin
  inherited;

  ContentPadding := 0;
end;

procedure TMdiWindowsDialog.CreateControls;
begin
  Width := Sc(400);
  Height := Sc(420);

  { 푸터를 먼저: alBottom 이 제 자리를 떼어 간 뒤에 목록이 남은 자리를 받는다 }
  FFooter := TDialogFooter.Create(ContentPanel, [dbOK, dbCancel]);
  FFooter.OnClick := DoFooterClick;
  FFooter.BtnCancel.Default := False;
  FFooter.BtnOK.Default := True;

  FList := TListBox.Create(Self);
  FList.Parent := ContentPanel;
  FList.AlignWithMargins := True;
  FList.Margins.SetBounds(Sc(16), Sc(16), Sc(16), Sc(8));
  FList.Align := alClient;
  FList.TabStop := True;
  FList.TabOrder := 0;
  FList.OnDblClickItem := DoListDblClick;

  for var I := 0 to High(FFrames) do
  begin
    var Title := if Assigned(FFrames[I].Form) then FFrames[I].Form.Caption else '';
    FList.Items.Add(Title);
    if FFrames[I] = FActive then
      FList.SelectedIndex := I;
  end;
end;

procedure TMdiWindowsDialog.DoStartUp;
begin
  inherited;

  if Assigned(FList) and FList.CanFocus then
    FList.SetFocus;
end;

function TMdiWindowsDialog.GetChosen: TMdiChildFrame;
begin
  Result := nil;

  if Assigned(FList) and (FList.SelectedIndex >= 0) and (FList.SelectedIndex <= High(FFrames)) then
    Result := FFrames[FList.SelectedIndex];
end;

procedure TMdiWindowsDialog.DoFooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
    ModalResult := mrOk
  else
    ModalResult := mrCancel;
end;

procedure TMdiWindowsDialog.DoListDblClick(ASender: TObject; AIndex: Integer);
begin
  ModalResult := mrOk;
end;

{$ENDREGION}

end.
