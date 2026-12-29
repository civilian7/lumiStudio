unit Vcl.ReportPdfDialog;

{ What the reader says of a PDF before it is written: a password, what a reader of it may do, a file for keeping
  (PDF/A), files in it. The "save as" of the preview and the viewer shows it after the file's name. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.CheckControls,
  Vcl.Bar,
  Vcl.Buttons,
  Vcl.ListView,
  Reporting.Pdf;
{$ENDREGION}

type
  TReportPdfDialog = class(TForm)
  private
    FPassword, FRepeated: TEdit;
    FAllowPrint, FAllowCopy, FAllowModify, FArchive: TCheckBox;
    FFiles: TListView;
    FRemove: TToolItem;
    FTools: TToolBar;
    { with their folders, as in the list }
    FFileNames: TList<string>;
    function NewCheck(const AName, ACaption: string; ALeft, ATop, AWidth: Integer; AChecked: Boolean): TCheckBox;
    function NewPassword(const AName, ACaption: string; ATop: Integer): TEdit;
    procedure ShowState(ASender: TObject);
    procedure FileChosen(ASender: TObject);
    procedure AddClicked(ASender: TObject);
    procedure RemoveClicked(ASender: TObject);
    procedure CloseAsked(ASender: TObject; var ACanClose: Boolean);
  public
    constructor CreateNew(AOwner: TComponent; ADummy: Integer = 0); override;
    destructor Destroy; override;
    procedure AddFile(const AFileName: string);
    { what was said. False: AProblem tells what is wrong with it }
    function Read(out AOptions: TReportPdfOptions; out AProblem: string): Boolean;
    property Password: TEdit read FPassword;
    property Repeated: TEdit read FRepeated;
    property AllowCopy: TCheckBox read FAllowCopy;
    property Archive: TCheckBox read FArchive;
  end;

{ False: the reader closed the dialog }
function AskReportPdfOptions(AOwner: TComponent; out AOptions: TReportPdfOptions): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.SysUtils,
  System.IOUtils,
  System.UITypes,
  System.CommonStrings,
  Reporting.PdfCrypt,
  Reporting.PdfArchive,
  Vcl.Labels,
  Vcl.Dialogs,
  Vcl.DialogFooter,
  Vcl.MessageDialog;
{$ENDREGION}

resourcestring
  SPdfOptionsCaption = 'PDF 저장 옵션';
  SPdfOptionsPassword = '열기 암호';
  SPdfOptionsRepeat = '암호 확인';
  SPdfOptionsMismatch = '두 암호가 서로 다릅니다';
  SPdfOptionsPrint = '인쇄 허용';
  SPdfOptionsCopy = '복사 허용';
  SPdfOptionsModify = '수정 허용';
  SPdfOptionsArchive = 'PDF/A (장기 보존용)';
  SPdfOptionsFiles = '첨부 파일';
  SPdfOptionsAdd = '추가...';
  SPdfOptionsRemove = '제거';

const
  { at 96 dots an inch }
  DialogWidth = 560;
  Margin = 16;
  LabelWidth = 120;
  RowHeight = 28;
  RowGap = 8;
  FilesHeight = 112;
  FooterRoom = 80;

constructor TReportPdfDialog.CreateNew(AOwner: TComponent; ADummy: Integer);
begin
  inherited CreateNew(AOwner, ADummy);
  FFileNames := TList<string>.Create;
  ScaleForCurrentDPI;
  Caption := SRes(@SPdfOptionsCaption);
  Position := poScreenCenter;
  BorderStyle := bsDialog;
  ClientWidth := ScaleValue(DialogWidth);
  ClientHeight := ScaleValue(Margin + 4 * (RowHeight + RowGap) + FilesHeight + FooterRoom);

  var RowTop := Margin;
  FPassword := NewPassword('Password', SRes(@SPdfOptionsPassword), RowTop);
  Inc(RowTop, RowHeight + RowGap);
  FRepeated := NewPassword('Repeated', SRes(@SPdfOptionsRepeat), RowTop);
  Inc(RowTop, RowHeight + RowGap);
  var CheckLeft := Margin + LabelWidth;
  var CheckWidth := (DialogWidth - CheckLeft - Margin) div 3;
  FAllowPrint := NewCheck('AllowPrint', SRes(@SPdfOptionsPrint), CheckLeft, RowTop, CheckWidth, True);
  FAllowCopy := NewCheck('AllowCopy', SRes(@SPdfOptionsCopy), CheckLeft + CheckWidth, RowTop, CheckWidth, True);
  FAllowModify := NewCheck('AllowModify', SRes(@SPdfOptionsModify), CheckLeft + 2 * CheckWidth, RowTop, CheckWidth, True);
  Inc(RowTop, RowHeight + RowGap);
  FArchive := NewCheck('Archive', SRes(@SPdfOptionsArchive), CheckLeft, RowTop, CheckWidth * 3, False);
  FArchive.OnChange := ShowState;
  Inc(RowTop, RowHeight + RowGap);

  var Title := TLabel.Create(Self);
  Title.Parent := Self;
  Title.AutoSize := False;
  Title.Caption := SRes(@SPdfOptionsFiles);
  Title.SetBounds(ScaleValue(Margin), ScaleValue(RowTop), ScaleValue(LabelWidth), ScaleValue(RowHeight));
  var ListWidth := DialogWidth - Margin - CheckLeft;
  FTools := TToolBar.Create(Self);
  FTools.Name := 'FileTools';
  FTools.Parent := Self;
  FTools.ShowHint := True;
  FTools.SetBounds(ScaleValue(CheckLeft), ScaleValue(RowTop), ScaleValue(ListWidth), ScaleValue(30));
  var Add := FTools.AddButton('add', procedure begin AddClicked(nil); end);
  Add.Hint := SRes(@SPdfOptionsAdd).TrimRight(['.']);
  FRemove := FTools.AddButton('trash', procedure begin RemoveClicked(nil); end);
  FRemove.Hint := SRes(@SPdfOptionsRemove);
  FFiles := TListView.Create(Self);
  FFiles.Name := 'Files';
  FFiles.Parent := Self;
  FFiles.ViewStyle := lvsReport;
  FFiles.HeaderSort := False;
  FFiles.Columns.Add(SRes(@SPdfOptionsFiles), ListWidth - 24);
  FFiles.SetBounds(ScaleValue(CheckLeft), ScaleValue(RowTop + 34), ScaleValue(ListWidth), ScaleValue(FilesHeight - 34));
  FFiles.OnSelect := FileChosen;
  TDialogFooter.Create(Self, [dbOK, dbCancel]).BtnOK.Default := True;
  OnCloseQuery := CloseAsked;
  ShowState(nil);
end;

destructor TReportPdfDialog.Destroy;
begin
  FFileNames.Free;
  inherited;
end;

function TReportPdfDialog.NewCheck(const AName, ACaption: string; ALeft, ATop, AWidth: Integer;
  AChecked: Boolean): TCheckBox;
begin
  Result := TCheckBox.Create(Self);
  Result.Name := AName;
  Result.Caption := ACaption;
  Result.Checked := AChecked;
  Result.Parent := Self;
  Result.SetBounds(ScaleValue(ALeft), ScaleValue(ATop), ScaleValue(AWidth), ScaleValue(RowHeight));
end;

function TReportPdfDialog.NewPassword(const AName, ACaption: string; ATop: Integer): TEdit;
begin
  var Title := TLabel.Create(Self);
  Title.Parent := Self;
  Title.AutoSize := False;
  Title.Caption := ACaption;
  Title.SetBounds(ScaleValue(Margin), ScaleValue(ATop), ScaleValue(LabelWidth), ScaleValue(RowHeight));
  Result := TEdit.Create(Self);
  Result.Name := AName;
  Result.Text := '';
  Result.PasswordChar := '*';
  Result.Parent := Self;
  Result.SetBounds(ScaleValue(Margin + LabelWidth), ScaleValue(ATop), ScaleValue(DialogWidth - LabelWidth - 2 * Margin),
    ScaleValue(RowHeight));
end;

{ a file for keeping has no password and forbids nothing }
procedure TReportPdfDialog.ShowState(ASender: TObject);
begin
  for var Editor in TArray<TControl>.Create(FPassword, FRepeated, FAllowPrint, FAllowCopy, FAllowModify) do
    Editor.Enabled := not FArchive.Checked;
  FRemove.Enabled := FFiles.SelectedIndex >= 0;
  FTools.Invalidate;
end;

procedure TReportPdfDialog.FileChosen(ASender: TObject);
begin
  ShowState(ASender);
end;

procedure TReportPdfDialog.AddFile(const AFileName: string);
begin
  if FFileNames.Contains(AFileName) then
    Exit;
  FFileNames.Add(AFileName);
  FFiles.Items.Add(TPath.GetFileName(AFileName));
end;

procedure TReportPdfDialog.AddClicked(ASender: TObject);
begin
  var Dialog := TOpenDialog.Create(Self);
  try
    Dialog.Options := Dialog.Options + [ofAllowMultiSelect, ofFileMustExist];
    if Dialog.Execute then
      for var FileName in Dialog.Files do
        AddFile(FileName);
  finally
    Dialog.Free;
  end;
  ShowState(nil);
end;

procedure TReportPdfDialog.RemoveClicked(ASender: TObject);
begin
  var Chosen := FFiles.SelectedIndex;
  if Chosen < 0 then
    Exit;
  FFileNames.Delete(Chosen);
  FFiles.Items.Clear;
  for var FileName in FFileNames do
    FFiles.Items.Add(TPath.GetFileName(FileName));
  FFiles.SelectedIndex := if Chosen < FFileNames.Count then Chosen else FFileNames.Count - 1;
  ShowState(nil);
end;

function TReportPdfDialog.Read(out AOptions: TReportPdfOptions; out AProblem: string): Boolean;
begin
  AProblem := '';
  AOptions := TReportPdfOptions.Default;
  AOptions.Archive := FArchive.Checked;
  if not AOptions.Archive then
  begin
    if FPassword.Text <> FRepeated.Text then
    begin
      AProblem := SRes(@SPdfOptionsMismatch);
      Exit(False);
    end;
    AOptions.Protection.OpenPassword := FPassword.Text;
    AOptions.Protection.AllowPrint := FAllowPrint.Checked;
    AOptions.Protection.AllowCopy := FAllowCopy.Checked;
    AOptions.Protection.AllowModify := FAllowModify.Checked;
  end;
  try
    for var FileName in FFileNames do
      AOptions.Attachments := AOptions.Attachments + [TReportPdfAttachment.FromFile(FileName)];
  except
    on Error: Exception do
      AProblem := Error.Message;
  end;
  Result := AProblem = '';
end;

procedure TReportPdfDialog.CloseAsked(ASender: TObject; var ACanClose: Boolean);
begin
  if ModalResult <> mrOk then
    Exit;
  var Options: TReportPdfOptions;
  var Problem: string;
  ACanClose := Read(Options, Problem);
  if not ACanClose then
    TMessageDialog.Error(Problem);
end;

function AskReportPdfOptions(AOwner: TComponent; out AOptions: TReportPdfOptions): Boolean;
begin
  AOptions := TReportPdfOptions.Default;
  var Dialog := TReportPdfDialog.CreateNew(AOwner);
  try
    var Problem: string;
    Result := (Dialog.ShowModal = mrOk) and Dialog.Read(AOptions, Problem);
  finally
    Dialog.Free;
  end;
end;

var
  ReportPdfResStrings: array[0..10] of TResStringItem;

initialization
  ReportPdfResStrings[0].Res := @SPdfOptionsCaption; ReportPdfResStrings[0].Name := 'SPdfOptionsCaption';
  ReportPdfResStrings[1].Res := @SPdfOptionsPassword; ReportPdfResStrings[1].Name := 'SPdfOptionsPassword';
  ReportPdfResStrings[2].Res := @SPdfOptionsRepeat; ReportPdfResStrings[2].Name := 'SPdfOptionsRepeat';
  ReportPdfResStrings[3].Res := @SPdfOptionsMismatch; ReportPdfResStrings[3].Name := 'SPdfOptionsMismatch';
  ReportPdfResStrings[4].Res := @SPdfOptionsPrint; ReportPdfResStrings[4].Name := 'SPdfOptionsPrint';
  ReportPdfResStrings[5].Res := @SPdfOptionsCopy; ReportPdfResStrings[5].Name := 'SPdfOptionsCopy';
  ReportPdfResStrings[6].Res := @SPdfOptionsModify; ReportPdfResStrings[6].Name := 'SPdfOptionsModify';
  ReportPdfResStrings[7].Res := @SPdfOptionsArchive; ReportPdfResStrings[7].Name := 'SPdfOptionsArchive';
  ReportPdfResStrings[8].Res := @SPdfOptionsFiles; ReportPdfResStrings[8].Name := 'SPdfOptionsFiles';
  ReportPdfResStrings[9].Res := @SPdfOptionsAdd; ReportPdfResStrings[9].Name := 'SPdfOptionsAdd';
  ReportPdfResStrings[10].Res := @SPdfOptionsRemove; ReportPdfResStrings[10].Name := 'SPdfOptionsRemove';
  RegisterLangStrings('Vcl.ReportPdfDialog', ReportPdfResStrings);

finalization
  UnregisterLangStrings(ReportPdfResStrings);

end.
