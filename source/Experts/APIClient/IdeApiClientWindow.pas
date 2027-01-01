unit IdeApiClientWindow;

{ The API client's window: the client (IdeApiClientView, on the engine Net.ApiClient.*) under a tool bar, its status below.
  The view opens no dialog; the collection's file is opened, saved and asked about here. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Messages, Vcl.Controls, Vcl.Forms, Vcl.StatusBar, Net.ApiClient.Model, IdeApiClientView;
{$ENDREGION}

type
  { A window of its own, beside the IDE's: its own taskbar button, never kept in front of the IDE. Closing frees it. }
  TApiClientWindow = class(TForm)
  strict private
    FView: TApiClientView;
    FStatus: TStatusBar;
    procedure ShowTitle;
    function ChooseFile(ASave: Boolean; const ATitle, AFilter: string; var AFileName: string): Boolean;
    procedure AskToClose(ASender: TObject; var ACanClose: Boolean);
    procedure Closing(ASender: TObject; var AAction: TCloseAction);
    procedure WindowKeys(var AMsg: TWMKey; var AHandled: Boolean);
  public
    { Made with a new collection in it, not shown. }
    constructor Create(AOwner: TComponent); override;
    { Asks about a changed collection: False when the user cancelled, or cancelled saving it. Unattended: True. }
    function ConfirmSave: Boolean;
    { Each of these asks about a changed collection first and does nothing when that is cancelled. }
    procedure NewCollection;
    { Takes over ACollection, also when the question is cancelled. }
    procedure TakeCollection(ACollection: TApiCollection);
    { Opens a collection file; '' asks for one. Raises when it cannot be read. }
    procedure OpenCollection(const AFileName: string = '');
    { Takes in a Postman or OpenAPI file; '' asks for one. }
    procedure ImportFile(const AFileName: string = '');
    { Makes the curl command on the clipboard a request; says so when there is none. }
    procedure ImportCurl;
    { Saves to the collection's file; asks for one when it has none. }
    procedure Save;
    procedure SaveAs;
    property View: TApiClientView read FView;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.Lang, Vcl.Dialogs, Vcl.Clipbrd, Vcl.Bar, IdeApiClientStrings;
{$ENDREGION}

constructor TApiClientWindow.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  BorderStyle := bsSizeable;
  Position := poScreenCenter;
  Width := ScaleValue(1180);
  Height := ScaleValue(760);
  OnCloseQuery := AskToClose;
  OnClose := Closing;
  OnShortCut := WindowKeys;

  FView := TApiClientView.Create(Self);
  FView.Name := 'ApiClient';
  FView.Parent := Self;
  FView.Align := alClient;

  { in the view's own line, before the environment }
  var Tools := TToolBar.Create(Self);
  Tools.Name := 'ApiClientTools';
  Tools.Parent := FView.TopPanel;
  Tools.Align := alLeft;
  Tools.AddButton('file-new', procedure begin NewCollection; end).Hint := SRes(@SApiWindowNew) + ' (Ctrl+N)';
  Tools.AddButton('file-open', procedure begin OpenCollection; end).Hint := SRes(@SApiWindowOpen) + ' (Ctrl+O)';
  Tools.AddButton('file-save', procedure begin Save; end).Hint := SRes(@SApiWindowSave) + ' (Ctrl+S)';
  Tools.AddButton('file-saveas', procedure begin SaveAs; end).Hint := SRes(@SApiWindowSaveAs) + ' (Ctrl+Shift+S)';
  Tools.AddSeparator;
  Tools.AddButton('arrow-to-bottom', procedure begin ImportFile; end).Hint := SRes(@SApiWindowImportFile);
  Tools.AddButton('terminal', procedure begin ImportCurl; end).Hint := SRes(@SApiWindowImportCurl);
  Tools.Width := Tools.ContentWidth + ScaleValue(8);

  FStatus := TStatusBar.Create(Self);
  FStatus.Name := 'ApiClientStatus';
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.SimplePanel := True;

  FView.OnStatus := procedure(const AText: string)
    begin
      FStatus.SimpleText := AText;
    end;
  FView.OnConfirm := function(const AText: string): Boolean
    begin
      Result := Application.Unattended or (MessageDlg(AText, mtConfirmation, [mbYes, mbNo], 0) = mrYes);
    end;
  FView.OnChooseFile := function(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean
    begin
      Result := ChooseFile(ASave, ATitle, '', AFileName);
    end;
  FView.OnModifiedChange := procedure(ASender: TObject)
    begin
      ShowTitle;
    end;
  ShowTitle;
end;

{ the collection's file (none yet: the tool's name alone), marked when changed }
procedure TApiClientWindow.ShowTitle;
begin
  var Title := SRes(@SApiWindowTitle);
  if FView.FileName <> '' then
    Title := ExtractFileName(FView.FileName) + (if FView.Modified then ' *' else '') + ' - ' + Title
  else if FView.Modified then
    Title := Title + ' *';
  Caption := Title;
end;

function TApiClientWindow.ChooseFile(ASave: Boolean; const ATitle, AFilter: string; var AFileName: string): Boolean;
begin
  if Application.Unattended then
    Exit(False);
  var Dialog: TOpenDialog := nil;
  if ASave then
    Dialog := TSaveDialog.Create(Self)
  else
    Dialog := TOpenDialog.Create(Self);
  try
    Dialog.Title := ATitle;
    Dialog.Filter := AFilter;
    Dialog.FileName := ExtractFileName(AFileName);
    if FView.FileName <> '' then
      Dialog.InitialDir := ExtractFilePath(FView.FileName);
    if ASave then
      Dialog.Options := Dialog.Options + [ofOverwritePrompt];
    Result := Dialog.Execute(Handle);
    if Result then
      AFileName := Dialog.FileName;
  finally
    Dialog.Free;
  end;
end;

function TApiClientWindow.ConfirmSave: Boolean;
begin
  if Application.Unattended or not FView.Modified then
    Exit(True);
  var Name := if FView.FileName <> '' then ExtractFileName(FView.FileName) else SRes(@SApiWindowTitle);
  case MessageDlg(SRes(@SApiWindowAskSave, [Name]), mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes:
      begin
        Save;
        { cancelled in the file dialog: it is still changed }
        Result := not FView.Modified;
      end;
    mrNo:
      Result := True;
  else
    Result := False;
  end;
end;

procedure TApiClientWindow.AskToClose(ASender: TObject; var ACanClose: Boolean);
begin
  ACanClose := ConfirmSave;
end;

procedure TApiClientWindow.Closing(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

procedure TApiClientWindow.NewCollection;
begin
  if not ConfirmSave then
    Exit;
  FView.NewCollection;
  ShowTitle;
end;

procedure TApiClientWindow.TakeCollection(ACollection: TApiCollection);
begin
  if not ConfirmSave then
  begin
    ACollection.Free;
    Exit;
  end;
  FView.TakeCollection(ACollection);
  ShowTitle;
end;

procedure TApiClientWindow.OpenCollection(const AFileName: string);
begin
  var Chosen := AFileName;
  if (Chosen = '') and not ChooseFile(False, SRes(@SApiWindowOpen), SRes(@SApiWindowFilter), Chosen) then
    Exit;
  if not ConfirmSave then
    Exit;
  FView.OpenFile(Chosen);
  ShowTitle;
end;

procedure TApiClientWindow.ImportFile(const AFileName: string);
begin
  var Chosen := AFileName;
  if (Chosen = '') and not ChooseFile(False, SRes(@SApiWindowImportFile), SRes(@SApiWindowImportFilter), Chosen) then
    Exit;
  if not ConfirmSave then
    Exit;
  if not FView.ImportFile(Chosen) and not Application.Unattended then
    ShowMessage(SRes(@SApiWindowNotImported, [ExtractFileName(Chosen)]));
  ShowTitle;
end;

procedure TApiClientWindow.ImportCurl;
begin
  var Command := Trim(Clipboard.AsText);
  if Command.StartsWith('curl', True) then
    FView.ImportCurl(Command)
  else
    FStatus.SimpleText := SRes(@SApiWindowNoCurl);
end;

procedure TApiClientWindow.Save;
begin
  if FView.FileName = '' then
    SaveAs
  else
  begin
    FView.SaveFile;
    ShowTitle;
  end;
end;

procedure TApiClientWindow.SaveAs;
begin
  var Chosen := if FView.FileName <> '' then FView.FileName else 'requests' + API_EXT;
  if not ChooseFile(True, SRes(@SApiWindowSaveAs), SRes(@SApiWindowFilter), Chosen) then
    Exit;
  if ExtractFileExt(Chosen) = '' then
    Chosen := Chosen + API_EXT;
  FView.SaveFile(Chosen);
  ShowTitle;
end;

procedure TApiClientWindow.WindowKeys(var AMsg: TWMKey; var AHandled: Boolean);
begin
  if (GetKeyState(VK_CONTROL) >= 0) or (GetKeyState(VK_MENU) < 0) then
    Exit;
  var Shifted := GetKeyState(VK_SHIFT) < 0;
  AHandled := True;
  case Char(AMsg.CharCode) of
    'S':
      if Shifted then
        SaveAs
      else
        Save;
    'N':
      if Shifted then
        AHandled := False
      else
        NewCollection;
    'O':
      if Shifted then
        AHandled := False
      else
        OpenCollection;
  else
    AHandled := False;
  end;
end;

end.
