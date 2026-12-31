unit MainUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.DBGrids,
  Vcl.DbNavigator,
  Vcl.DataControls,
  StoreData;

type
  TMainForm = class(TForm)
  published
    SearchLabel: TLabel;
    SearchEdit: TEdit;
    Navigator: TDbNavigator;
    CustomerGrid: TDbGrid;
    NameLabel: TLabel;
    NameEdit: TDbEdit;
    PhoneLabel: TLabel;
    PhoneEdit: TDbEdit;
    MemoLabel: TLabel;
    MemoEdit: TDbEdit;
    procedure SearchEditChange(Sender: TObject);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.form}

procedure TMainForm.SearchEditChange(Sender: TObject);
begin
  StoreModule.Search(SearchEdit.Text);
end;

end.
