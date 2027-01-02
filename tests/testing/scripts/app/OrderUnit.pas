unit OrderUnit;

{ The form the scripts of tests/testing/scripts do things on. }

interface

uses
  System.SysUtils, System.Classes, Vcl.Controls, Vcl.Forms, Vcl.Edit, Vcl.Buttons, Vcl.Labels, Vcl.Timers;

type
  TOrderForm = class(TForm)
    edtQty: TEdit;
    btnAdd: TButton;
    btnSave: TButton;
    lblSum: TLabel;
    lblState: TLabel;
    tmrSave: TTimer;
    procedure btnAddClick(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure tmrSaveTimer(Sender: TObject);
  private
    FSum: Integer;
  end;

implementation

{$R *.form}

procedure TOrderForm.btnAddClick(Sender: TObject);
begin
  FSum := FSum + StrToInt(edtQty.Text) * 1000;
  lblSum.Caption := Format('%.0n', [FSum * 1.0], TFormatSettings.Invariant);
end;

procedure TOrderForm.btnSaveClick(Sender: TObject);
begin
  lblState.Caption := 'saving';
  tmrSave.Enabled := True;
end;

procedure TOrderForm.tmrSaveTimer(Sender: TObject);
begin
  tmrSave.Enabled := False;
  lblState.Caption := 'saved';
end;

end.
