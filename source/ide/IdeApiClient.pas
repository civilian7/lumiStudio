unit IdeApiClient;

{ the API client tool (Tools > API Client): a tab of the IDE's editor area holding the client (IdeApiClientView, on the
  engine Net.ApiClient.*), the collection opened and saved here - the view itself opens no dialog - and the changed
  collection asked about when the tab closes - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.WinControls, Vcl.PageControl, Net.ApiClient.Model, IdeApiClientView;
{$ENDREGION}

type
  TIdeApiClient = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    Tab: TPageTabSheet;
    View: TApiClientView;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { the tab shown (made, with a new collection, the first time) }
    procedure Show;
    procedure NewCollection;
    { a collection file chosen and opened }
    procedure OpenCollection;
    { a collection made elsewhere (a service's routes), not in a file yet; taken over }
    procedure ShowCollection(ACollection: TApiCollection);
    { the collection saved: to its file, or to a chosen one when it has none }
    procedure Save;
    procedure SaveAs;
    { a Postman or OpenAPI file chosen and taken in }
    procedure ImportFile;
    procedure EditEnvironments;
    { the folder or request selected in the tree sent, one request after another }
    procedure Run;
    { the curl command on the clipboard made a request }
    procedure ImportCurl;
    { True when the tab is this tool's }
    function Owns(APage: TPageTabSheet): Boolean;
    { a changed collection asked about: False when cancelled }
    function ConfirmSave: Boolean;
    { the tab was closed }
    procedure Closed;
    function Modified: Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Base.Dialogs, Vcl.Base.Forms, Vcl.Clipbrd, System.Lang, Win32.UI.WindowsAndMessaging,
  IdeShell, IdeStrings;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeApiClientShell = class helper for TIdeApiClient
    function Shell: TIdeShell; inline;
    procedure SetCaption;
    { the dialogs of the view, which opens none itself: False without one when nobody is there to answer }
    function Confirmed(const AText: string): Boolean;
    function FileChosen(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean;
  end;

function TIdeApiClientShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ the tab's caption: the collection's file (or the tool's name), marked when changed }
procedure TIdeApiClientShell.SetCaption;
begin
  if Tab = nil then
    Exit;
  var Name := SRes(@SApiClientTab);
  if (View <> nil) and (View.FileName <> '') then
    Name := ExtractFileName(View.FileName);
  if Modified then
    Name := Name + ' *';
  Tab.Caption := Name;
  if (View <> nil) and (View.FileName <> '') then
    Tab.Hint := View.FileName
  else
    Tab.Hint := '';
end;

function TIdeApiClientShell.Confirmed(const AText: string): Boolean;
begin
  Result := Vcl.Base.Forms.Application.Unattended or
    (ShowMessageBox(AText, mkConfirmation, [mbnYes, mbnNo]) = IDYES);
end;

function TIdeApiClientShell.FileChosen(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean;
begin
  if Vcl.Base.Forms.Application.Unattended then
    Exit(False);
  var Dialog: Vcl.Base.Dialogs.TFileDialog := nil;
  if ASave then
    Dialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil)
  else
    Dialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    Dialog.Title := ATitle;
    Dialog.FileName := ExtractFileName(AFileName);
    if View.FileName <> '' then
      Dialog.InitialDir := ExtractFilePath(View.FileName);
    Result := Dialog.Execute(Shell.Handle);
    if Result then
      AFileName := Dialog.FileName;
  finally
    Dialog.Free;
  end;
end;

constructor TIdeApiClient.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeApiClient.Show;
begin
  if Tab = nil then
  begin
    Tab := Shell.Tabs.AddTab(SRes(@SApiClientTab));
    View := TApiClientView.Create(Shell);
    View.Parent := Tab;
    View.Align := alClient;
    View.OnStatus := procedure(const AText: string)
      begin
        if AText <> '' then
          Shell.Log(AText);
      end;
    View.OnConfirm := function(const AText: string): Boolean
      begin
        Result := Confirmed(AText);
      end;
    View.OnChooseFile := function(ASave: Boolean; const ATitle: string; var AFileName: string): Boolean
      begin
        Result := FileChosen(ASave, ATitle, AFileName);
      end;
    View.OnModifiedChange := procedure(ASender: TObject)
      begin
        SetCaption;
      end;
    View.NewCollection;
    SetCaption;
  end;
  Shell.Tabs.ActivePage := Tab;
  Shell.FormDesigner.PlaceDesigns;
  Shell.UpdateChrome;
end;

procedure TIdeApiClient.NewCollection;
begin
  Show;
  if not ConfirmSave then
    Exit;
  View.NewCollection;
  SetCaption;
end;

procedure TIdeApiClient.ShowCollection(ACollection: TApiCollection);
begin
  Show;
  if not ConfirmSave then
  begin
    ACollection.Free;
    Exit;
  end;
  View.TakeCollection(ACollection);
  SetCaption;
end;

procedure TIdeApiClient.OpenCollection;
begin
  var Dialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    Dialog.Filter := SRes(@SApiClientFilter);
    if not Dialog.Execute(Shell.Handle) then
      Exit;
    Show;
    if not ConfirmSave then
      Exit;
    View.OpenFile(Dialog.FileName);
    SetCaption;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeApiClient.ImportFile;
begin
  var Dialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    Dialog.Filter := SRes(@SApiClientImportFilter);
    if not Dialog.Execute(Shell.Handle) then
      Exit;
    Show;
    if not ConfirmSave then
      Exit;
    if not View.ImportFile(Dialog.FileName) and not Vcl.Base.Forms.Application.Unattended then
      ShowMessageBox(SRes(@SApiClientNotImported, [ExtractFileName(Dialog.FileName)]));
    SetCaption;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeApiClient.EditEnvironments;
begin
  Show;
  View.EditEnvironments;
end;

procedure TIdeApiClient.Run;
begin
  Show;
  View.RunSelected;
end;

procedure TIdeApiClient.Save;
begin
  if View = nil then
    Exit;
  if View.FileName = '' then
    SaveAs
  else
  begin
    View.SaveFile;
    SetCaption;
  end;
end;

procedure TIdeApiClient.SaveAs;
begin
  if View = nil then
    Exit;
  var Dialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
  try
    Dialog.Filter := SRes(@SApiClientFilter);
    if View.FileName <> '' then
    begin
      Dialog.InitialDir := ExtractFilePath(View.FileName);
      Dialog.FileName := ExtractFileName(View.FileName);
    end
    else
      Dialog.FileName := 'requests' + API_EXT;
    if not Dialog.Execute(Shell.Handle) then
      Exit;
    var FileName := Dialog.FileName;
    if ExtractFileExt(FileName) = '' then
      FileName := FileName + API_EXT;
    View.SaveFile(FileName);
    SetCaption;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeApiClient.ImportCurl;
begin
  var Command := Trim(Clipboard.AsText);
  if not Command.StartsWith('curl', True) then
  begin
    Shell.Log(SRes(@SApiClientNoCurl));
    if not Vcl.Base.Forms.Application.Unattended then
      ShowMessageBox(SRes(@SApiClientNoCurl));
    Exit;
  end;
  Show;
  View.ImportCurl(Command);
end;

function TIdeApiClient.Owns(APage: TPageTabSheet): Boolean;
begin
  Result := (Tab <> nil) and (APage = Tab);
end;

function TIdeApiClient.Modified: Boolean;
begin
  Result := (View <> nil) and View.Modified;
end;

function TIdeApiClient.ConfirmSave: Boolean;
begin
  Result := True;
  if Vcl.Base.Forms.Application.Unattended or not Modified then
    Exit;
  var Name := SRes(@SApiClientTab);
  if View.FileName <> '' then
    Name := ExtractFileName(View.FileName);
  case ShowMessageBox(SRes(@SAskSave, [Name]), mkConfirmation, [mbnYes, mbnNo, mbnCancel]) of
    IDYES:
      begin
        Save;
        { a save cancelled in its dialog leaves the collection changed: the close stops }
        Result := not Modified;
      end;
    IDNO: ;
  else
    Result := False;
  end;
end;

procedure TIdeApiClient.Closed;
begin
  Tab := nil;
  View := nil;
end;

end.
