unit Vcl.DBCtrls;

{ Delphi's Vcl.DBCtrls for MoonCompiler (FPC): TFieldDataLink, the link a
  data-aware control keeps to one field of a data source (on Data.DB's
  TDataLink). The VCL's data-aware controls themselves (TDBEdit ...) are not
  here: SC has its own. }

interface

uses
  SysUtils, Classes, Data.DB;

type
  TFieldDataLink = class(TDataLink)
  private
    FField: TField;
    FFieldName: string;
    FControl: TComponent;
    FEditing: Boolean;
    FModified: Boolean;
    FRefusal: string;
    FOnDataChange: TNotifyEvent;
    FOnEditingChange: TNotifyEvent;
    FOnCollect: TNotifyEvent;
    FKeptBack: Boolean;
    { left without being asked, by KeptBack }
    FUnasked: Boolean;
    FOnUpdateData: TNotifyEvent;
    FOnActiveChange: TNotifyEvent;
    procedure SetFieldName(const AValue: string);
    procedure SetField(AValue: TField);
    procedure SetEditing(AValue: Boolean);
    procedure UpdateField;
    function GetCanModify: Boolean;
  protected
    procedure ActiveChanged; override;
    { a grid drawing its rows moves the data set through them (IsScanEcho): not a change of this field's record }
    procedure DataSetChanged; override;
    procedure EditingChanged; override;
    procedure FocusControl(Field: TFieldRef); override;
    procedure LayoutChanged; override;
    procedure RecordChanged(Field: TField); override;
    procedure UpdateData; override;
  public
    { put the data set in edit mode for this field; False if it cannot }
    function Edit: Boolean;
    { the control changed the value: UpdateRecord will write it back }
    procedure Modified;
    { show the field's value again (forget the control's change) }
    procedure Reset;
    { The field did not take the control's value and still does not: it is asked again, what it depends on may be
      right by now. AReason: what it said }
    function Refused(out AReason: string): Boolean;
    property CanModify: Boolean read GetCanModify;
    property Control: TComponent read FControl write FControl;
    property Editing: Boolean read FEditing;
    property Field: TField read FField;
    property FieldName: string read FFieldName write SetFieldName;
    { Modified, and neither written nor forgotten yet }
    property IsModified: Boolean read FModified;
    property OnDataChange: TNotifyEvent read FOnDataChange write FOnDataChange;
    property OnEditingChange: TNotifyEvent read FOnEditingChange write FOnEditingChange;
    { before the record is written: fetch what the control was told late or not yet, and call Modified }
    { UpdateData writes nothing, what was typed goes on waiting: a cancel button takes the focus away (TControl.HoldsTyped) }
    property KeptBack: Boolean read FKeptBack write FKeptBack;
    property OnCollect: TNotifyEvent read FOnCollect write FOnCollect;
    property OnUpdateData: TNotifyEvent read FOnUpdateData write FOnUpdateData;
    property OnActiveChange: TNotifyEvent read FOnActiveChange write FOnActiveChange;
  end;

implementation

uses
  Vcl.Base.Controls,
  Vcl.DataSetBinding;

procedure TFieldDataLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
    Exit;
  inherited;
  { posted, another record, a new one: Esc in the field must not bring back what the record before had. The control
    does not notice by itself when both have the same text }
  if FControl is Vcl.Base.Controls.TControl then
    Vcl.Base.Controls.TControl(FControl).KeepEdit;
end;

procedure TFieldDataLink.SetFieldName(const AValue: string);
begin
  if FFieldName <> AValue then
  begin
    FFieldName := AValue;
    UpdateField;
  end;
end;

procedure TFieldDataLink.SetField(AValue: TField);
begin
  if FField <> AValue then
  begin
    FField := AValue;
    EditingChanged;
    RecordChanged(nil);
  end;
end;

{ the field the name stands for in the active data set }
procedure TFieldDataLink.UpdateField;
begin
  if Active and (FFieldName <> '') then
    SetField(DataSet.FieldByName(FFieldName))
  else
    SetField(nil);
end;

procedure TFieldDataLink.SetEditing(AValue: Boolean);
begin
  if FEditing <> AValue then
  begin
    FEditing := AValue;
    FModified := False;
    FUnasked := False;
    FRefusal := '';
    if Assigned(FOnEditingChange) then
      FOnEditingChange(Self);
  end;
end;

function TFieldDataLink.GetCanModify: Boolean;
begin
  Result := not ReadOnly and Assigned(FField) and FField.CanModify;
end;

function TFieldDataLink.Edit: Boolean;
begin
  if CanModify then
    inherited Edit;
  Result := FEditing;
end;

procedure TFieldDataLink.Modified;
begin
  FModified := True;
end;

procedure TFieldDataLink.Reset;
begin
  RecordChanged(nil);
end;

procedure TFieldDataLink.ActiveChanged;
begin
  UpdateField;
  if Assigned(FOnActiveChange) then
    FOnActiveChange(Self);
end;

procedure TFieldDataLink.EditingChanged;
begin
  SetEditing(inherited Editing and CanModify);
end;

procedure TFieldDataLink.FocusControl(Field: TFieldRef);
begin
  if Assigned(Field) and Assigned(Field^) and (Field^ = FField) and Assigned(FControl) then
    Field^ := nil;
end;

procedure TFieldDataLink.LayoutChanged;
begin
  UpdateField;
end;

procedure TFieldDataLink.RecordChanged(Field: TField);
begin
  if (Field = nil) or (Field = FField) then
  begin
    if Assigned(FOnDataChange) then
      FOnDataChange(Self);
    FModified := False;
    FUnasked := False;
    FRefusal := '';
  end;
end;

procedure TFieldDataLink.UpdateData;
begin
  if FKeptBack then
  begin
    FUnasked := FEditing;
    Exit;
  end;
  FUnasked := False;
  if Assigned(FField) and Assigned(FOnCollect) then
    FOnCollect(Self);
  if FModified then
  begin
    if Assigned(FField) and Assigned(FOnUpdateData) then
      try
        FOnUpdateData(Self);
      except
        on E: Exception do
        begin
          FRefusal := E.Message;
          raise;
        end;
      end;
    FModified := False;
  end;
  FRefusal := '';
end;

function TFieldDataLink.Refused(out AReason: string): Boolean;
begin
  AReason := '';
  if not FUnasked and (not FModified or (FRefusal = '')) then
    Exit(False);
  try
    UpdateData;
  except
    on E: Exception do
      AReason := E.Message;
  end;
  Result := FModified;
end;

end.
