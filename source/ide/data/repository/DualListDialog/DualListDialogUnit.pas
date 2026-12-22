unit DualListDialogUnit;

interface

uses
  System.Classes,
  Vcl.Base.Forms,
  Vcl.Labels,
  Vcl.ListBox,
  Vcl.Buttons;

type
  TDualListDialog = class(TForm)
  published
    SourceLabel: TLabel;
    SourceList: TListBox;
    AddButton: TButton;
    AddAllButton: TButton;
    RemoveButton: TButton;
    RemoveAllButton: TButton;
    TargetLabel: TLabel;
    TargetList: TListBox;
    OkButton: TButton;
    CancelButton: TButton;
    procedure AddClick(Sender: TObject);
    procedure AddAllClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure RemoveAllClick(Sender: TObject);
  end;

implementation

{$R *.form}

procedure MoveItem(ASource, ATarget: TListBox; AIndex: Integer);
begin
  if AIndex < 0 then
    Exit;
  ATarget.Items.Add(ASource.Items[AIndex].Caption);
  ASource.Items.Delete(AIndex);
  if AIndex >= ASource.Items.Count then
    AIndex := ASource.Items.Count - 1;
  ASource.SelectedIndex := AIndex;
end;

procedure TDualListDialog.AddClick(Sender: TObject);
begin
  MoveItem(SourceList, TargetList, SourceList.SelectedIndex);
end;

procedure TDualListDialog.AddAllClick(Sender: TObject);
begin
  while SourceList.Items.Count > 0 do
    MoveItem(SourceList, TargetList, 0);
end;

procedure TDualListDialog.RemoveClick(Sender: TObject);
begin
  MoveItem(TargetList, SourceList, TargetList.SelectedIndex);
end;

procedure TDualListDialog.RemoveAllClick(Sender: TObject);
begin
  while TargetList.Items.Count > 0 do
    MoveItem(TargetList, SourceList, 0);
end;

end.
