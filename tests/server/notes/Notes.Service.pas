unit Notes.Service;

{ A small service to add to a server, replace (..\notes.next) and remove. It does not start with the title "broken":
  what a check does not see. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Server.Contract,
  Server.Validation;
{$ENDREGION}

type
  TNoteSettings = record
    [VRequired]
    Title: string;
  end;

  TNote = record
    Text: string;
  end;

  TNotesService = class(TLumiService)
  strict private
    FSettings: TNoteSettings;
    function First(const ACall: TServiceCall; const AInput: TNoInput): TNote;
    function Last(const ACall: TServiceCall; const AInput: TNoInput): TNote;
  public
    procedure Start(const AHost: TServiceHost); override;
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

implementation

procedure TNotesService.Start(const AHost: TServiceHost);
begin
  FSettings := AHost.Settings<TNoteSettings>;
  if (FSettings.Title = 'broken') and not AHost.Checking then
    raise Exception.Create('the notes are broken');
end;

procedure TNotesService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.Get<TNote>('/first', First).AllowAnonymous;
  ARoutes.Get<TNote>('/last', Last).AllowAnonymous;
end;

function TNotesService.First(const ACall: TServiceCall; const AInput: TNoInput): TNote;
begin
  Result.Text := FSettings.Title;
end;

function TNotesService.Last(const ACall: TServiceCall; const AInput: TNoInput): TNote;
begin
  Result.Text := 'last';
end;

initialization
  RegisterService('notes', TNotesService);

end.
