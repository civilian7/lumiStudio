unit AboutBoxUnit;

interface

uses
  System.Classes,
  Vcl.Base.Forms,
  Vcl.Labels,
  Vcl.Buttons;

type
  TAboutBox = class(TForm)
  published
    TitleLabel: TLabel;
    VersionLabel: TLabel;
    CompanyLabel: TLabel;
    OkButton: TButton;
    procedure FormCreate(Sender: TObject);
  end;

implementation

uses
  System.AppInfo,
  System.Utils,
  Vcl.AboutDialog;

{$R *.form}

procedure TAboutBox.FormCreate(Sender: TObject);
begin
  TitleLabel.Caption := TAppInfo.Title;
  CompanyLabel.Caption := TAppInfo.Company;
  { the version the build put in the program (Project Options > Version Info). A window that needs no design of its own:
    Vcl.AboutDialog's TAboutDialog.Execute }
  VersionLabel.Caption := ShortVersion(GetAppVersion);
end;

end.
