{ The form that came with the original component (uMain.pas), with FBC.HotKey and TGlobalHotKey renamed. The key is F13
  instead of F2: F2 would be taken from the programs of the person at the PC. ShowMessage writes down what it is told. }
unit PortedMain;

interface

uses
  Winapi.Windows,
  Winapi.Messages,

  System.SysUtils,
  System.Variants,
  System.Classes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Dialogs,

  Vcl.GlobalHotKeys;

type
  TfrmMain = class(TForm)
  private
    FHotKeys: TGlobalHotKeys;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  frmMain: TfrmMain;
  Shown: string;

implementation

{$R *.form}

procedure ShowMessage(const AText: string);
begin
  Shown := Shown + AText + ';';
end;

constructor TfrmMain.Create(AOwner: TComponent);
begin
  inherited;

  TGlobalHotKeys.Instance.Add('핫키1', MOD_NONE, VK_F13,
    procedure
    begin
      ShowMessage('F13 눌림');
    end
  );

  TGlobalHotKeys.Instance.Add('핫키2', MOD_ALT, VK_F13,
    procedure
    begin
      ShowMessage('Alt+F13 눌림');
    end
  );

  TGlobalHotKeys.Instance.Add('핫키3', MOD_ALT OR MOD_CTRL, VK_F13,
    procedure
    begin
      ShowMessage('Alt+Ctrl+F13 눌림');
    end
  );
end;

destructor TfrmMain.Destroy;
begin
  inherited;
end;

end.
