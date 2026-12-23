unit DemoOrder;

{ A screen of the demo: a frame that works with the shell. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Value,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Memo,
  AppShell.Intf;
{$ENDREGION}

type
  { a frame that knows the shell: it refuses to close while its memo is changed, and closes itself }
  TOrderScreen = class(TWinFrame, IShellScreen)
    NoteMemo: TMemo;
    PatientEdit: TEdit;
    TitleLabel: TLabel;
  private
    FInstanceId: Integer;
    FShell: IAppShell;
  public
    constructor Create(AOwner: TComponent); override;
    function CanClose: Boolean;
    function DeclaredCommands: TArray<string>;
    procedure HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
    procedure ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
  end;

implementation

{$R *.form}

constructor TOrderScreen.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := '처방 입력';
end;

function TOrderScreen.CanClose: Boolean;
begin
  Result := NoteMemo.Lines.Count = 0;
  if not Result and Assigned(FShell) then
    FShell.Notify('저장하지 않은 메모가 있어 닫지 않았습니다', nkWarning);
end;

function TOrderScreen.DeclaredCommands: TArray<string>;
begin
  Result := nil;
end;

procedure TOrderScreen.HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
begin
end;

procedure TOrderScreen.ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
begin
  FShell := AShell;
  FInstanceId := AInstanceId;
end;

end.
