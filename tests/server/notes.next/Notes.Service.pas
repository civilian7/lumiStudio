unit Notes.Service;

{ The next build of ..\notes: /last is gone and /first answers another type. }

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

  TLongNote = record
    Text: string;
  end;

  TNotesService = class(TLumiService)
  strict private
    FSettings: TNoteSettings;
    function First(const ACall: TServiceCall; const AInput: TNoInput): TLongNote;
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
  ARoutes.Get<TLongNote>('/first', First).AllowAnonymous;
end;

function TNotesService.First(const ACall: TServiceCall; const AInput: TNoInput): TLongNote;
begin
  Result.Text := 'next ' + FSettings.Title;
end;

initialization
  RegisterService('notes', TNotesService);

end.
