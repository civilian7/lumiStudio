unit MainUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Ribbon,
  Vcl.Memo,
  Vcl.StatusBar;

type
  TMainForm = class(TForm)
    Ribbon: TRibbon;
    Editor: TMemo;
    StatusBar: TStatusBar;
    procedure RibbonItemClick(ASender: TObject; AItem: TRibbonItem);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.form}

procedure TMainForm.RibbonItemClick(ASender: TObject; AItem: TRibbonItem);
begin
  { what each command does goes here, or on the item's own OnClick or Action }
  if AItem.Caption = '$(new)' then
    Editor.Clear
  else if AItem.Caption = '$(cut)' then
    Editor.CutToClipboard
  else if AItem.Caption = '$(copy)' then
    Editor.CopyToClipboard
  else if AItem.Caption = '$(paste)' then
    Editor.PasteFromClipboard
  else if AItem.Caption = '$(wrap)' then
    Editor.WordWrap := AItem.Checked;
  StatusBar.SimplePanel := True;
  StatusBar.SimpleText := AItem.Caption;
end;

end.
