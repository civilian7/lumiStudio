unit MainUnit;

interface

uses
  System.SysUtils,
  System.Classes,
  Vcl.Forms,
  Vcl.Bar,
  Vcl.Menus;

type
  TMainForm = class(TForm)
    MainMenuBar: TMenuBar;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    FCount: Integer;
    procedure NewDocument;
  end;

var
  MainForm: TMainForm;

implementation

uses
  ChildUnit;

{$R *.form}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  var FileMenu := MainMenuBar.AddMenu('$(file)');
  FileMenu.AddItem('$(new)',
    procedure(ASender: TObject)
    begin
      NewDocument;
    end);
  FileMenu.AddItem('$(exit)',
    procedure(ASender: TObject)
    begin
      Close;
    end);

  var WindowsMenu := MainMenuBar.AddMenu('$(window)');
  WindowsMenu.AddItem('$(cascade)',
    procedure(ASender: TObject)
    begin
      Cascade;
    end);
  WindowsMenu.AddItem('$(tile)',
    procedure(ASender: TObject)
    begin
      Tile;
    end);
  { the open windows are listed below these }
  WindowMenu := WindowsMenu;
end;

procedure TMainForm.FormShow(Sender: TObject);
begin
  { the first document, once the window is there to hold it }
  if FCount = 0 then
    NewDocument;
end;

procedure TMainForm.NewDocument;
begin
  Inc(FCount);
  var Child := TChildForm.Create(Application);
  Child.Caption := '$(document) ' + FCount.ToString;
end;

end.
