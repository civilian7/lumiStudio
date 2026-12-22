unit MainUnit;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Buttons,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.ComboBox,
  Vcl.CheckControls,
  Vcl.Bar,
  Vcl.ActionList,
  Vcl.PageControl,
  Vcl.DBGrids,
  BaseUnit,
  AddressUnit;
{$ENDREGION}

type
  TMainForm = class(TBaseForm)
  published
    MenuBar: TMenuBar;
    Tools: TToolBar;
    Actions: TActionList;
    ActOpen: TAction;
    ActPrint: TAction;
    ActAbout: TAction;
    CodeLabel: TLabel;
    CodeEdit: TEdit;
    PasswordLabel: TLabel;
    PasswordEdit: TEdit;
    NamelessEdit: TEdit;
    StateLabel: TLabel;
    StateCombo: TComboBox;
    MailCheck: TCheckBox;
    AddressGroup: TGroupBox;
    Address: TAddressFrame;
    Pages: TPageControl;
    NoteTab: TPageTabSheet;
    NoteMemo: TMemo;
    HiddenTab: TPageTabSheet;
    HiddenButton: TButton;
    OrderGrid: TDbGrid;
    procedure OpenExecute(ASender: TObject);
    procedure PrintExecute(ASender: TObject);
    procedure AboutExecute(ASender: TObject);
    procedure RefreshClick(ASender: TObject);
    procedure ExportTextClick(ASender: TObject);
    procedure ExportSheetClick(ASender: TObject);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.form}

procedure TMainForm.OpenExecute(ASender: TObject);
begin
end;

procedure TMainForm.PrintExecute(ASender: TObject);
begin
end;

procedure TMainForm.AboutExecute(ASender: TObject);
begin
end;

procedure TMainForm.RefreshClick(ASender: TObject);
begin
end;

procedure TMainForm.ExportTextClick(ASender: TObject);
begin
end;

procedure TMainForm.ExportSheetClick(ASender: TObject);
begin
end;

end.
