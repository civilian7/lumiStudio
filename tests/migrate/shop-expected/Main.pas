unit Main;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics, Vcl.Controls,
  Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Buttons, Vcl.Menus,
  DelphiButton, Vcl.Edit, Vcl.Labels, Vcl.ListBox, Vcl.Bar, Vcl.PageControl, Adapters;

type
  TMainForm = class(TForm)
    MainMenu: TMenuBar;
    { migrate: FileItem: TMenuItem; }
    { migrate: CloseItem: TMenuItem; }
    Pages: TPageControl;
    OrderSheet: TPageTabSheet;
    NameEdit: TEdit;
    AddButton: TBitBtn;
    List: TListBox;
    Total: TLabel;
    Clock: TTimer;
    Grid: TVendorGrid;
    procedure AddButtonClick(Sender: TObject);
    procedure CloseItemClick(Sender: TObject);
    procedure ClockTimer(Sender: TObject);
    procedure FormCreate(Sender: TObject);
  private
    FSum: Currency; // so far
    procedure Show(ASheet: TPageTabSheet);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.form}

uses
  Prices;

procedure TMainForm.FormCreate(Sender: TObject);
var
  Report: TStringList;
begin
  Pages.ActivePage := OrderSheet;
  { migrate: NameEdit.Ctl3D := False };
  Grid.BeginUpdate;
  try
    Grid.ColCount := 2;
    Grid.Cells[0, 0] := 'Name';
    Grid.Cells[1, 0] := 'Price';
  finally
    Grid.EndUpdate;
  end;
  Grid.Repaint;

  { the test: one order, what the form has then }
  if ParamCount = 0 then
    Exit;
  NameEdit.Text := 'tea';
  AddButtonClick(AddButton);
  Report := TStringList.Create;
  try
    Report.Add(Total.Caption);
    Report.Add(IntToStr(List.Strings.Count));
    Report.Add(IntToStr(Grid.ColCount));
    Report.Add(NameEdit.Text + '.');
    Report.Add(Pages.ActivePage.Name);
    Report.SaveToFile(ParamStr(1));
  finally
    Report.Free;
  end;
  Halt(0);
end;

procedure TMainForm.AddButtonClick(Sender: TObject);
begin
  if NameEdit.Text = '' then
  begin
    NameEdit.Color := clYellow;
    MessageDlg('A name, please', mtWarning, [mbOK], 0);
    Exit;
  end;
  List.Strings.Add(NameEdit.Text);
  FSum := FSum + PriceOf(NameEdit.Text);
  Total.Caption := FormatFloat('0.00', FSum);
  Grid.AddRow(NameEdit.Text, 1);
  if Grid.IsFull then
    Grid.SaveToExcel('all.xls');
  Show(OrderSheet);
  NameEdit.Clear;
end;

procedure TMainForm.Show(ASheet: TPageTabSheet);
begin
  (ASheet.Parent as TPageControl).ActivePage := ASheet;
end;

procedure TMainForm.ClockTimer(Sender: TObject);
begin
  Caption := 'Shop ' + TimeToStr(Now);
end;

procedure TMainForm.CloseItemClick(Sender: TObject);
begin
  Close;
end;

end.
