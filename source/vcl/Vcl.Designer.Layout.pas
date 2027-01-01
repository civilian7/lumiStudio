unit Vcl.Designer.Layout;

{ The form designer's arranging commands beyond aligning (what GExperts and CnPack add to Delphi's): spacing, same
  size, selecting alike controls, labels tied to their inputs, wrapping in a container, tab order by place, copied
  bounds and anchors. Each works on a designer's selection and tells it when the form changed. }

interface

{$REGION 'uses'}
uses
  Vcl.Designer;
{$ENDREGION}

type
  { what SpaceSelection does to the gaps }
  TDesignGap = (dgMore, dgLess, dgNone);
  TDesignPick = (dpSameClass, dpSiblings, dpChildren);
  TDesignAnchorPreset = (daStretchAcross, daStretchBoth, daFollowRight, daFollowBottom, daTopLeft);

{ The gaps between the selected controls of one parent, across or down, made AStep more or less, or none; the first
  stays }
procedure SpaceSelection(ADesigner: TFormDesigner; AAcross: Boolean; AGap: TDesignGap; AStep: Single);
{ the selection's widths (or heights) as the first selected one's }
procedure SameSizeAsFirst(ADesigner: TFormDesigner; AWidth: Boolean);
{ the selection: every control of the first one's class, its siblings, or its children }
procedure PickControls(ADesigner: TFormDesigner; APick: TDesignPick);
{ Each label with no LabelPosition (the selected ones, none selected: all) tied to the input beside it: FocusControl,
  LabelPosition by where it stands, LabelSpacing by how far. The result: how many }
function AttachLabels(ADesigner: TFormDesigner): Integer;
{ tab order down and across, in the selected container (else the form) and the containers in it }
procedure TabOrderByPlace(ADesigner: TFormDesigner);
{ a new AClassName (TPanel, TGroupBox) around the selected controls of one parent, which move into it. Inherited
  controls and tab sheets stay where they are: a form file cannot say a new parent for the first, and a sheet is a
  page of its page control. One step of Undo }
procedure WrapSelection(ADesigner: TFormDesigner; const AClassName: string);
{ the selected container (else the form) just large enough for what is in it; an empty selected container: nothing }
procedure FitToContents(ADesigner: TFormDesigner);
{ the first selected control's place and size, kept for the two below }
procedure CopyControlBounds(ADesigner: TFormDesigner);
procedure PasteControlSize(ADesigner: TFormDesigner);
{ the selection moved as a whole: its first control to the copied place }
procedure PasteControlPosition(ADesigner: TFormDesigner);
procedure AnchorSelection(ADesigner: TFormDesigner; APreset: TDesignAnchorPreset);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Math,
  System.TypInfo,
  Vcl.Controls,
  Vcl.Labels,
  Vcl.FormFile,
  Vcl.PageControl,
  Vcl.Panel,
  Vcl.CheckControls,
  Vcl.ScrollBox,
  Vcl.Base.Controls,
  Vcl.WinControls;
{$ENDREGION}

var
  GCopied: record
    Held: Boolean;
    Left, Top, Width, Height: Single;
  end;

{ where AContainer's children are: a scroll box's or a page's own area }
function HolderOf(AContainer: TControl): TControl;
begin
  var Holder := FormChildParent(AContainer);
  Result := if Holder is TControl then TControl(Holder) else AContainer;
end;

{ Whether AControl is one to put others in. TControl.AcceptsControls does not say it: it is True for an edit too }
function IsBox(AControl: TControl): Boolean;
begin
  Result := (AControl is TCustomPanel) or (AControl is TCustomGroupBox) or (AControl is TScrollBox) or
    (AControl is TPageControl) or (AControl is TPageTabSheet);
end;

{ the selected controls: not the form, not a non-visual component's tile }
function Picked(ADesigner: TFormDesigner): TArray<TControl>;
begin
  Result := nil;
  for var I := 0 to ADesigner.SelectionCount - 1 do
  begin
    var Control := ADesigner.Selection[I];
    if (Control <> ADesigner.Form) and not (Control is TComponentTile) then
      Result := Result + [Control];
  end;
end;

{ the form's own controls under AParent }
function DesignedChildren(ADesigner: TFormDesigner; AParent: TControl): TArray<TControl>;
begin
  Result := nil;
  var Form := ADesigner.Form;
  for var I := 0 to Form.ComponentCount - 1 do
    if (Form.Components[I] is TControl) and (TControl(Form.Components[I]).Parent = AParent) then
      Result := Result + [TControl(Form.Components[I])];
end;

procedure SelectOnly(ADesigner: TFormDesigner; const AControls: TArray<TControl>);
begin
  if Length(AControls) = 0 then
    Exit;
  ADesigner.Select(AControls[0]);
  for var I := 1 to High(AControls) do
    ADesigner.ToggleSelection(AControls[I]);
end;

procedure SortByPlace(var AControls: TArray<TControl>; AAcross: Boolean);
begin
  for var I := 1 to High(AControls) do
    for var J := I downto 1 do
    begin
      var Before := AControls[J - 1];
      var After := AControls[J];
      if (if AAcross then Before.Left <= After.Left else Before.Top <= After.Top) then
        Break;
      AControls[J - 1] := After;
      AControls[J] := Before;
    end;
end;

procedure SpaceSelection(ADesigner: TFormDesigner; AAcross: Boolean; AGap: TDesignGap; AStep: Single);
begin
  if ADesigner.Locked then
    Exit;
  var All := Picked(ADesigner);
  if Length(All) < 2 then
    Exit;
  var Controls: TArray<TControl> := nil;
  for var Control in All do
    if Control.Parent = All[0].Parent then
      Controls := Controls + [Control];
  SortByPlace(Controls, AAcross);
  { the gaps as they are before anything moves }
  var Gaps: TArray<Single>;
  SetLength(Gaps, Length(Controls));
  for var I := 1 to High(Controls) do
    Gaps[I] := if AAcross then Controls[I].Left - Controls[I - 1].Left - Controls[I - 1].Width
      else Controls[I].Top - Controls[I - 1].Top - Controls[I - 1].Height;
  for var I := 1 to High(Controls) do
  begin
    var Gap := case AGap of
      dgMore: Gaps[I] + AStep;
      dgLess: Gaps[I] - AStep;
      else 0;
    var Previous := Controls[I - 1];
    var Control := Controls[I];
    if AAcross then
      Control.SetBounds(Previous.Left + Previous.Width + Gap, Control.Top, Control.Width, Control.Height)
    else
      Control.SetBounds(Control.Left, Previous.Top + Previous.Height + Gap, Control.Width, Control.Height);
  end;
  ADesigner.Modified;
end;

procedure SameSizeAsFirst(ADesigner: TFormDesigner; AWidth: Boolean);
begin
  var Controls := Picked(ADesigner);
  if ADesigner.Locked or (Length(Controls) < 2) then
    Exit;
  var First := ADesigner.Selected;
  for var Control in Controls do
    if AWidth then
      Control.SetBounds(Control.Left, Control.Top, First.Width, Control.Height)
    else
      Control.SetBounds(Control.Left, Control.Top, Control.Width, First.Height);
  ADesigner.Modified;
end;

procedure PickControls(ADesigner: TFormDesigner; APick: TDesignPick);
begin
  var First := ADesigner.Selected;
  if First = nil then
    Exit;
  var Found: TArray<TControl> := nil;
  case APick of
    dpSameClass:
      begin
        if First = ADesigner.Form then
          Exit;
        var Form := ADesigner.Form;
        for var I := 0 to Form.ComponentCount - 1 do
          if (Form.Components[I] is TControl) and (Form.Components[I].ClassType = First.ClassType) then
            Found := Found + [TControl(Form.Components[I])];
      end;
    dpSiblings:
      if (First <> ADesigner.Form) and Assigned(First.Parent) then
        Found := DesignedChildren(ADesigner, First.Parent);
    dpChildren:
      Found := DesignedChildren(ADesigner, First);
  end;
  SelectOnly(ADesigner, Found);
end;

function AttachLabels(ADesigner: TFormDesigner): Integer;
const
  REACH = 160;
  OVERLAP = 6;
begin
  Result := 0;
  if ADesigner.Locked then
    Exit;
  var Form := ADesigner.Form;
  var Labels: TArray<TControl> := nil;
  for var Control in Picked(ADesigner) do
    if Control is TCustomLabel then
      Labels := Labels + [Control];
  if Length(Labels) = 0 then
    for var I := 0 to Form.ComponentCount - 1 do
      if Form.Components[I] is TCustomLabel then
        Labels := Labels + [TControl(Form.Components[I])];

  { what already has a label is not given another }
  var Taken := autofree TList.Create;
  for var I := 0 to Form.ComponentCount - 1 do
    if (Form.Components[I] is TCustomLabel) and (TCustomLabel(Form.Components[I]).LabelPosition <> lpNone) then
      Taken.Add(TCustomLabel(Form.Components[I]).FocusControl);

  for var Control in Labels do
  begin
    var Caption := TCustomLabel(Control);
    if Caption.LabelPosition <> lpNone then
      Continue;
    var Best: TWinControl := nil;
    var BestPosition := lpNone;
    var BestGap: Single := REACH;
    var Own := Caption.FocusControl;
    for var Other in DesignedChildren(ADesigner, Caption.Parent) do
    begin
      if not (Other is TWinControl) or (Other = Caption) or (Taken.IndexOf(Other) >= 0) then
        Continue;
      if Assigned(Own) and (Other <> Own) then
        Continue;
      { an input: one that takes the focus and is not a container of others }
      if not TWinControl(Other).TabStop or IsBox(Other) then
        Continue;
      var Across := (Caption.Top < Other.Top + Other.Height) and (Caption.Top + Caption.Height > Other.Top);
      var Down := (Caption.Left < Other.Left + Other.Width) and (Caption.Left + Caption.Width > Other.Left);
      var Position := lpNone;
      var Gap: Single := 0;
      if Across and (Caption.Left + Caption.Width <= Other.Left + OVERLAP) then
      begin
        Position := lpLeft;
        Gap := Other.Left - Caption.Left - Caption.Width;
      end
      else if Down and (Caption.Top + Caption.Height <= Other.Top + OVERLAP) then
      begin
        Position := lpAbove;
        Gap := Other.Top - Caption.Top - Caption.Height;
      end
      else if Across and (Caption.Left >= Other.Left + Other.Width - OVERLAP) then
      begin
        Position := lpRight;
        Gap := Caption.Left - Other.Left - Other.Width;
      end
      else if Down and (Caption.Top >= Other.Top + Other.Height - OVERLAP) then
      begin
        Position := lpBelow;
        Gap := Caption.Top - Other.Top - Other.Height;
      end;
      if (Position <> lpNone) and (Gap < BestGap) then
      begin
        Best := TWinControl(Other);
        BestPosition := Position;
        BestGap := Gap;
      end;
    end;
    if Best = nil then
      Continue;
    Caption.FocusControl := Best;
    { a left label keeps its width, so that the column of labels keeps its left edge }
    if BestPosition = lpLeft then
      Caption.AutoSize := False;
    { pixels here, 96 DPI in the property }
    Caption.LabelSpacing := Round(Max(BestGap, 0) * 96 / Max(Caption.CurrentPPI, 96));
    Caption.LabelPosition := BestPosition;
    Taken.Add(Best);
    Inc(Result);
  end;
  if Result > 0 then
    ADesigner.Modified;
end;

{ the selected container, else the form }
function Container(ADesigner: TFormDesigner): TControl;
begin
  Result := ADesigner.Selected;
  if (Result = nil) or (Result is TComponentTile) or (Length(DesignedChildren(ADesigner, HolderOf(Result))) = 0) then
    Result := ADesigner.Form;
end;

procedure OrderTabs(ADesigner: TFormDesigner; AParent: TControl);
begin
  var Children := DesignedChildren(ADesigner, AParent);
  { by rows: tops within a few pixels are one row, read across }
  for var I := 1 to High(Children) do
    for var J := I downto 1 do
    begin
      var Before := Children[J - 1];
      var After := Children[J];
      var SameRow := Abs(Before.Top - After.Top) <= 8;
      if (if SameRow then Before.Left <= After.Left else Before.Top < After.Top) then
        Break;
      Children[J - 1] := After;
      Children[J] := Before;
    end;
  var Order := 0;
  for var Child in Children do
  begin
    if Child is TWinControl then
    begin
      TWinControl(Child).TabOrder := Order;
      Inc(Order);
    end;
    OrderTabs(ADesigner, Child);
  end;
end;

procedure TabOrderByPlace(ADesigner: TFormDesigner);
begin
  if ADesigner.Locked then
    Exit;
  OrderTabs(ADesigner, Container(ADesigner));
  ADesigner.Modified;
end;

procedure WrapSelection(ADesigner: TFormDesigner; const AClassName: string);
const
  MARGIN = 8;
  CAPTION_ROOM = 20;
begin
  var All: TArray<TControl> := nil;
  for var Control in Picked(ADesigner) do
    if not ADesigner.IsInherited(Control) and not (Control is TPageTabSheet) then
      All := All + [Control];
  if ADesigner.Locked or (Length(All) = 0) then
    Exit;
  var BoxClass := GetClass(AClassName);
  if (BoxClass = nil) or not BoxClass.InheritsFrom(TControl) then
    Exit;
  var Parent := All[0].Parent;
  var Controls: TArray<TControl> := nil;
  var Left: Single := All[0].Left;
  var Top: Single := All[0].Top;
  var Right: Single := Left;
  var Bottom: Single := Top;
  for var Control in All do
    if Control.Parent = Parent then
    begin
      Controls := Controls + [Control];
      Left := Min(Left, Control.Left);
      Top := Min(Top, Control.Top);
      Right := Max(Right, Control.Left + Control.Width);
      Bottom := Max(Bottom, Control.Top + Control.Height);
    end;
  var Above := if SameText(AClassName, 'TGroupBox') then CAPTION_ROOM else MARGIN;
  ADesigner.BeginChange;
  defer ADesigner.EndChange;
  var Box := ADesigner.AddControl(TControlClass(BoxClass), if Parent = ADesigner.Form then nil else Parent,
    Left - MARGIN, Top - Above);
  Box.SetBounds(Left - MARGIN, Top - Above, Right - Left + 2 * MARGIN, Bottom - Top + Above + MARGIN);
  if SameText(AClassName, 'TPanel') and (GetPropInfo(Box, 'Caption') <> nil) then
    SetStrProp(Box, 'Caption', '');
  var Holder := HolderOf(Box);
  { a label placed by its input goes along with it: the inputs first }
  for var Pass := 0 to 1 do
    for var Control in Controls do
      if (Control is TCustomLabel) = (Pass = 1) then
      begin
        var X := Control.Left - Box.Left;
        var Y := Control.Top - Box.Top;
        Control.Parent := Holder;
        Control.SetBounds(X, Y, Control.Width, Control.Height);
      end;
  ADesigner.Select(Box);
  ADesigner.Modified;
end;

procedure FitToContents(ADesigner: TFormDesigner);
const
  MARGIN = 8;
begin
  if ADesigner.Locked then
    Exit;
  var Selected := ADesigner.Selected;
  var Box := Container(ADesigner);
  { an empty container chosen: not the form in its place }
  if Assigned(Selected) and (Selected <> Box) and IsBox(Selected) then
    Exit;
  var Holder := HolderOf(Box);
  var Right: Single := 0;
  var Bottom: Single := 0;
  for var Child in DesignedChildren(ADesigner, Holder) do
    { an aligned one takes what it is given: it does not say how much is needed }
    if Child.Align = alNone then
    begin
      Right := Max(Right, Child.Left + Child.Width);
      Bottom := Max(Bottom, Child.Top + Child.Height);
    end;
  if (Right = 0) or (Bottom = 0) then
    Exit;
  var Client := Holder.ClientRect;
  Box.SetBounds(Box.Left, Box.Top, Box.Width + Right + MARGIN - (Client.Right - Client.Left),
    Box.Height + Bottom + MARGIN - (Client.Bottom - Client.Top));
  ADesigner.Modified;
end;

procedure CopyControlBounds(ADesigner: TFormDesigner);
begin
  var First := ADesigner.Selected;
  if First = nil then
    Exit;
  GCopied.Held := True;
  GCopied.Left := First.Left;
  GCopied.Top := First.Top;
  GCopied.Width := First.Width;
  GCopied.Height := First.Height;
end;

procedure PasteControlSize(ADesigner: TFormDesigner);
begin
  if not GCopied.Held or ADesigner.Locked then
    Exit;
  var Controls := Picked(ADesigner);
  for var Control in Controls do
    Control.SetBounds(Control.Left, Control.Top, GCopied.Width, GCopied.Height);
  if Length(Controls) > 0 then
    ADesigner.Modified;
end;

procedure PasteControlPosition(ADesigner: TFormDesigner);
begin
  var Controls := Picked(ADesigner);
  if not GCopied.Held or ADesigner.Locked or (Length(Controls) = 0) then
    Exit;
  var X := GCopied.Left - ADesigner.Selected.Left;
  var Y := GCopied.Top - ADesigner.Selected.Top;
  for var Control in Controls do
    Control.SetBounds(Control.Left + X, Control.Top + Y, Control.Width, Control.Height);
  ADesigner.Modified;
end;

procedure AnchorSelection(ADesigner: TFormDesigner; APreset: TDesignAnchorPreset);
begin
  var Controls := Picked(ADesigner);
  if ADesigner.Locked or (Length(Controls) = 0) then
    Exit;
  var Names := case APreset of
    daStretchAcross: '[akLeft,akTop,akRight]';
    daStretchBoth: '[akLeft,akTop,akRight,akBottom]';
    daFollowRight: '[akTop,akRight]';
    daFollowBottom: '[akLeft,akBottom]';
    else '[akLeft,akTop]';
  for var Control in Controls do
    if GetPropInfo(Control, 'Anchors') <> nil then
      SetSetProp(Control, 'Anchors', Names);
  ADesigner.Modified;
end;

end.
