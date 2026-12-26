unit DelphiLabeledEdit;

{ Delphi's TLabeledEdit for a converted project: a text box with a label beside it that moves, shows and is enabled with
  it. lumi migrate puts the unit into the project; it is the project's from then on.

  The label is a control on the edit's own parent, as Delphi's is: a click on it, or Alt and its letter, goes to the
  edit. }

interface

{$REGION 'uses'}
uses
  System.Classes, System.SysUtils, System.Types, System.UITypes, Vcl.Controls, Vcl.FormFile, Vcl.Labels, Vcl.Mask;
{$ENDREGION}

type
  TLabelPosition = (lpAbove, lpBelow, lpLeft, lpRight);

  { the edit places it: Left and Top are not kept in the form }
  TBoundLabel = class(TCustomLabel)
  protected
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    property Caption;
    property Color;
    property Font;
    property Left stored False;
    property Top stored False;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

  TCustomLabeledEdit = class(TMaskEdit)
  private
    FEditLabel: TBoundLabel;
    FLabelPosition: TLabelPosition;
    FLabelSpacing: Integer;
    procedure SetLabelPosition(AValue: TLabelPosition);
    procedure SetLabelSpacing(AValue: Integer);
    procedure PlaceLabel;
  protected
    procedure SetParent(AParent: TWinControl); override;
    procedure SetName(const NewName: TComponentName); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure VisibleChanged; override;
    procedure EnabledChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Single); overload; override;
    property EditLabel: TBoundLabel read FEditLabel;
    property LabelPosition: TLabelPosition read FLabelPosition write SetLabelPosition default lpAbove;
    { between the label and the edit }
    property LabelSpacing: Integer read FLabelSpacing write SetLabelSpacing default 3;
  end;

  TLabeledEdit = class(TCustomLabeledEdit)
  published
    property EditLabel;
    property LabelPosition;
    property LabelSpacing;
  end;

implementation

{ TBoundLabel }

constructor TBoundLabel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Name := 'SubLabel';
  SetSubComponent(True);
  if AOwner is TWinControl then
    FocusControl := TWinControl(AOwner);
end;

{ another caption or font }
procedure TBoundLabel.Resize;
begin
  inherited;
  if Owner is TCustomLabeledEdit then
    TCustomLabeledEdit(Owner).PlaceLabel;
end;

{ TCustomLabeledEdit }

constructor TCustomLabeledEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLabelSpacing := 3;
  FEditLabel := TBoundLabel.Create(Self);
end;

procedure TCustomLabeledEdit.PlaceLabel;
begin
  if (FEditLabel = nil) or (Parent = nil) or (csDestroying in ComponentState) then
    Exit;
  var LabelWidth := FEditLabel.Width;
  var LabelHeight := FEditLabel.Height;
  var LabelLeft := Left;
  var LabelTop := Top + (Height - LabelHeight) div 2;
  case FLabelPosition of
    lpAbove, lpBelow:
      begin
        case Alignment of
          taRightJustify: LabelLeft := Left + Width - LabelWidth;
          taCenter: LabelLeft := Left + (Width - LabelWidth) div 2;
        end;
        LabelTop := if FLabelPosition = lpAbove then Top - LabelHeight - FLabelSpacing else Top + Height + FLabelSpacing;
      end;
    lpLeft: LabelLeft := Left - LabelWidth - FLabelSpacing;
    lpRight: LabelLeft := Left + Width + FLabelSpacing;
  end;
  if (FEditLabel.Left <> LabelLeft) or (FEditLabel.Top <> LabelTop) then
    FEditLabel.SetBounds(LabelLeft, LabelTop, LabelWidth, LabelHeight);
end;

procedure TCustomLabeledEdit.SetBounds(ALeft, ATop, AWidth, AHeight: Single);
begin
  inherited SetBounds(ALeft, ATop, AWidth, AHeight);
  PlaceLabel;
end;

procedure TCustomLabeledEdit.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  if FEditLabel = nil then
    Exit;
  FEditLabel.Parent := AParent;
  FEditLabel.Visible := Visible;
  FEditLabel.Enabled := Enabled;
  PlaceLabel;
end;

{ in the designer the caption follows the name until it is given one }
procedure TCustomLabeledEdit.SetName(const NewName: TComponentName);
begin
  var Follows := (csDesigning in ComponentState) and not (csLoading in ComponentState) and Assigned(FEditLabel) and
    ((FEditLabel.Caption = '') or SameText(FEditLabel.Caption, Name));
  inherited SetName(NewName);
  if Follows then
    FEditLabel.Caption := NewName;
end;

procedure TCustomLabeledEdit.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FEditLabel) then
    FEditLabel := nil;
end;

procedure TCustomLabeledEdit.VisibleChanged;
begin
  inherited;
  if Assigned(FEditLabel) then
    FEditLabel.Visible := Visible;
end;

procedure TCustomLabeledEdit.EnabledChanged;
begin
  inherited;
  if Assigned(FEditLabel) then
    FEditLabel.Enabled := Enabled;
end;

procedure TCustomLabeledEdit.SetLabelPosition(AValue: TLabelPosition);
begin
  if FLabelPosition = AValue then
    Exit;
  FLabelPosition := AValue;
  PlaceLabel;
end;

procedure TCustomLabeledEdit.SetLabelSpacing(AValue: Integer);
begin
  if FLabelSpacing = AValue then
    Exit;
  FLabelSpacing := AValue;
  PlaceLabel;
end;

initialization
  RegisterFormClasses([TLabeledEdit], 'Delphi');

end.
