unit Duplicate.Service;

interface

implementation

{$REGION 'uses'}
uses
  Server.Contract;
{$ENDREGION}

type
  TDuplicateService = class(TLumiService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

procedure TDuplicateService.Routes(const ARoutes: TServiceRoutes);
begin
end;

initialization
  RegisterService('customers', TDuplicateService);

end.
