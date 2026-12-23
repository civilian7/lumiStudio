unit Trouble.Service;

{ What goes wrong in a service, on purpose: slow requests, failures in the middle of a transaction, a secret in an
  exception's text. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Components,
  Server.Contract,
  Server.Validation;
{$ENDREGION}

type
  TTroubleHost = record
    [VRequired]
    Address: string;
    Since: TDateTime;
  end;

  TTroubleMood = (mdCalm, mdLoud);

  { a field of each kind, for the shape of the settings }
  TTroubleSettings = record
    [VRequired]
    [VMaxLength(20)]
    Greeting: string;
    ApiPassword: string;
    [VMin(1)]
    [VMax(9)]
    Tries: Integer;
    Mood: TTroubleMood;
    Hosts: TArray<TTroubleHost>;
  end;

  TTroubleAnswer = record
    Text: string;
  end;

  TTroubleService = class(TLumiService)
  strict private
    FSettings: TTroubleSettings;
    function Greet(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
    function LeaveTransaction(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
    function RaiseSecret(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
    function RaiseInTransaction(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
    function Sleepy(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
  public
    procedure Start(const AHost: TServiceHost); override;
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

implementation

procedure TTroubleService.Start(const AHost: TServiceHost);
begin
  FSettings := AHost.Settings<TTroubleSettings>;
end;

procedure TTroubleService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.UsesDatabase;
  ARoutes.Get<TTroubleAnswer>('/greet', Greet).AllowAnonymous;
  ARoutes.Get<TTroubleAnswer>('/sleep/:ms', Sleepy).AllowAnonymous;
  ARoutes.Get<TTroubleAnswer>('/secret', RaiseSecret).AllowAnonymous;
  ARoutes.Get<TTroubleAnswer>('/raise', RaiseInTransaction).AllowAnonymous;
  ARoutes.Get<TTroubleAnswer>('/leave', LeaveTransaction).AllowAnonymous;
end;

function TTroubleService.Greet(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
begin
  Result.Text := FSettings.Greeting;
end;

function TTroubleService.Sleepy(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
begin
  Sleep(ACall.PathInteger('ms'));
  Result.Text := 'slept';
end;

function TTroubleService.RaiseSecret(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
begin
  raise Exception.Create('sign-in with ' + FSettings.ApiPassword + ' failed');
end;

procedure AddRow(const ACall: TServiceCall; const AName: string);
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := ACall.Database;
  Query.SQL.Text := 'insert into customers (name, phone, email, row_version) values (:name, '''', '''', 1)';
  Query.ParamByName('name').AsString := AName;
  Query.ExecSQL;
end;

function TTroubleService.RaiseInTransaction(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
begin
  ACall.InTransaction(
    procedure
    begin
      AddRow(ACall, 'raised');
      raise Exception.Create('in the middle');
    end);
  Result.Text := '';
end;

function TTroubleService.LeaveTransaction(const ACall: TServiceCall; const AInput: TNoInput): TTroubleAnswer;
begin
  ACall.Database.StartTransaction;
  AddRow(ACall, 'left');
  Result.Text := 'left';
end;

initialization
  RegisterService('trouble', TTroubleService);

end.
