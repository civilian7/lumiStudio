unit IdeApiClientExpert;

{ The API client as an expert of the IDE: Tools > API Client and its commands, which open its window (IdeApiClientWindow). }

interface

procedure Register;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.Json, Vcl.Forms, Vcl.Commands, Vcl.IdeServices, Net.ApiClient.Model,
  IdeApiClientWindow;
{$ENDREGION}

const
  SettingsSection = 'apiClient';

type
  TApiClientExpert = class(TIdeExpert)
  strict private
    FWindow: TApiClientWindow;
    procedure WindowDestroyed(ASender: TObject);
    procedure ReadPlace;
    procedure WritePlace;
    { the window in front, made the first time }
    function Window: TApiClientWindow;
    procedure AddCommands;
  public
    constructor Create; override;
    destructor Destroy; override;
    function CanClose: Boolean; override;
  end;

constructor TApiClientExpert.Create;
begin
  inherited Create;
  AddCommands;
  Services.Menus.AddItem('tools', 'tools.apiClient.show', 'tools.serviceRoutes');
end;

destructor TApiClientExpert.Destroy;
begin
  FWindow.Free;
  inherited Destroy;
end;

function TApiClientExpert.CanClose: Boolean;
begin
  Result := (FWindow = nil) or FWindow.ConfirmSave;
end;

procedure TApiClientExpert.AddCommands;
const
  PathSchema = '{"type":"object","properties":{"path":{"type":"string","description":"the file; without it the user is asked"}}}';
begin
  AddCommand('tools.apiClient.show', 'AP&I Client', 'API 클라이언트(&I)', 'globe',
    procedure(ACall: TCommandCall)
    begin
      Window;
    end);
  AddCommand('tools.apiClient.new', 'API Client: New Collection', 'API 클라이언트: 새 컬렉션', 'file-new',
    procedure(ACall: TCommandCall)
    begin
      { one made elsewhere (the service routes page), not in a file yet }
      if ACall.HasArg('collection') then
        Window.TakeCollection(TApiCollection.FromJson(ACall.Args.O['collection'].ToJSON))
      else
        Window.NewCollection;
    end, '{"type":"object","properties":{"collection":{"type":"object","description":"a lumi-api document to show; without it an empty collection"}}}');
  AddCommand('tools.apiClient.open', 'API Client: Open Collection', 'API 클라이언트: 컬렉션 열기', 'file-open',
    procedure(ACall: TCommandCall)
    begin
      Window.OpenCollection(ACall.ArgText('path'));
    end, PathSchema);
  AddCommand('tools.apiClient.importFile', 'API Client: Import Postman or OpenAPI File', 'API 클라이언트: Postman·OpenAPI 파일 가져오기',
    'arrow-to-bottom',
    procedure(ACall: TCommandCall)
    begin
      Window.ImportFile(ACall.ArgText('path'));
    end, PathSchema);
  AddCommand('tools.apiClient.importCurl', 'API Client: Import curl from Clipboard', 'API 클라이언트: 클립보드의 curl 가져오기', 'terminal',
    procedure(ACall: TCommandCall)
    begin
      Window.ImportCurl;
    end);
  AddCommand('tools.apiClient.environments', 'API Client: Edit Environments', 'API 클라이언트: 환경 편집', 'settings',
    procedure(ACall: TCommandCall)
    begin
      Window.View.EditEnvironments;
    end);
  AddCommand('tools.apiClient.run', 'API Client: Run Selected Folder', 'API 클라이언트: 선택한 폴더 실행', 'play',
    procedure(ACall: TCommandCall)
    begin
      Window.View.RunSelected;
    end);
end;

function TApiClientExpert.Window: TApiClientWindow;
begin
  if FWindow = nil then
  begin
    FWindow := TApiClientWindow.Create(nil);
    FWindow.OnDestroy := WindowDestroyed;
    ReadPlace;
  end;
  if FWindow.WindowState = wsMinimized then
    FWindow.WindowState := wsNormal;
  FWindow.Show;
  FWindow.BringToFront;
  Result := FWindow;
end;

procedure TApiClientExpert.WindowDestroyed(ASender: TObject);
begin
  WritePlace;
  FWindow := nil;
end;

{ where it was: left,top,width,height of the normal window, then 1 when maximized }
procedure TApiClientExpert.ReadPlace;
begin
  var Parts := string(Services.Options.Setting(SettingsSection, 'window')).Split([',']);
  if Length(Parts) <> 5 then
    Exit;
  var Place := TRect.Create(StrToIntDef(Parts[0], 0), StrToIntDef(Parts[1], 0), 0, 0);
  Place.Width := StrToIntDef(Parts[2], 0);
  Place.Height := StrToIntDef(Parts[3], 0);
  { a monitor that is gone: the middle of the screen }
  if (Place.Width < 200) or (Place.Height < 150) or not Screen.DesktopRect.IntersectsWith(Place) then
    Exit;
  FWindow.Position := poDesigned;
  FWindow.BoundsRect := Place;
  if Parts[4] = '1' then
    FWindow.WindowState := wsMaximized;
end;

procedure TApiClientExpert.WritePlace;
begin
  if Application.Unattended or (FWindow.WindowState = wsMinimized) then
    Exit;
  var Place := FWindow.BoundsRect;
  var Maximized := FWindow.WindowState = wsMaximized;
  if Maximized then
  begin
    { the size under the maximized one stays as it was kept }
    var Kept := string(Services.Options.Setting(SettingsSection, 'window')).Split([',']);
    if Length(Kept) = 5 then
      Place := TRect.Create(StrToIntDef(Kept[0], 0), StrToIntDef(Kept[1], 0), StrToIntDef(Kept[0], 0) + StrToIntDef(Kept[2], 0),
        StrToIntDef(Kept[1], 0) + StrToIntDef(Kept[3], 0));
  end;
  Services.Options.SetSetting(SettingsSection, 'window', WideString(Format('%d,%d,%d,%d,%d', [Place.Left, Place.Top, Place.Width,
    Place.Height, Ord(Maximized)])));
end;

procedure Register;
begin
  RegisterIdeExpert(TApiClientExpert.Create);
end;

end.
