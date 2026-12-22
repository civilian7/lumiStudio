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
  System.SysUtils,
  System.AppInfo;

{$R *.form}

procedure TAboutBox.FormCreate(Sender: TObject);
begin
  TitleLabel.Caption := TAppInfo.Title;
  CompanyLabel.Caption := TAppInfo.Company;
  { the version the build put in the program (Project Options > Version Info) }
  var Version := GetFileVersion(ParamStr(0));
  if Version <> Cardinal(-1) then
    VersionLabel.Caption := Format('%d.%d', [Version shr 16, Version and $FFFF]);
end;

end.
