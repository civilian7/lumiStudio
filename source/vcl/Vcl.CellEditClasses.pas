/// <summary>Controls that edit one cell of a <c>TGrid</c> or a <c>TGridPanel</c>, by class name, and the cell's text in and
/// out of them.</summary>
unit Vcl.CellEditClasses;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Controls;
{$ENDREGION}

/// <summary>The class names <see cref="CellEditClass"/> knows without <c>RegisterClass</c>.</summary>
function CellEditClassNames: TArray<string>;
/// <summary>The control class of that name: one of <see cref="CellEditClassNames"/> or one the program registered with
/// <c>RegisterClass</c>. nil when there is none or it is no control.</summary>
function CellEditClass(const AName: string): TComponentClass;
/// <summary>Puts a cell's text into the control. A combo box takes APickList first. A control it does not know gets it in the first
/// published one of <c>Text</c>, <c>Checked</c>, <c>Value</c> and <c>Caption</c>.</summary>
procedure WriteCellEditor(AEditor: TControl; const AText: string; APickList: TStrings);
/// <summary>The control's value as a cell's text: numbers with a point, dates as <c>yyyy-mm-dd</c>, colors by name.</summary>
function ReadCellEditor(AEditor: TControl): string;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Decimals,
  System.Math,
  System.SysUtils,
  System.TypInfo,
  System.UITypes,
  Vcl.ButtonEdit,
  Vcl.CheckControls,
  Vcl.Color,
  Vcl.ColorButton,
  Vcl.ComboBox,
  Vcl.DateTimePicker,
  Vcl.Edit,
  Vcl.Graphics,
  Vcl.IPEdit,
  Vcl.Mask,
  Vcl.Memo,
  Vcl.Samples.Spin;
{$ENDREGION}

type
  TAnyComponentClass = class of TComponent;

const
  CELL_EDIT_CLASSES: array[0..11] of TAnyComponentClass = (TEdit, TComboBox, TSpinEdit, TDateTimePicker, TCheckBox, TMemo,
    TMaskEdit, TButtonEdit, TColorButton, TFileEdit, TDirectoryEdit, TIPEdit);

function CellEditClassNames: TArray<string>;
begin
  Result := nil;
  for var One in CELL_EDIT_CLASSES do
    Result := Result + [string(One.ClassName)];
end;

function CellEditClass(const AName: string): TComponentClass;
begin
  for var One in CELL_EDIT_CLASSES do
    if SameText(One.ClassName, AName) then
      Exit(One);
  var Found := GetClass(AName);
  Result := if Assigned(Found) and Found.InheritsFrom(TCustomControl) then TComponentClass(Found) else nil;
end;

function ReadCellDate(const AText: string; out AValue: TDateTime): Boolean;
begin
  { 저장된 날짜는 대개 ISO 꼴이다 — PC 의 날짜 형식보다 먼저 읽는다. }
  Result := TryISO8601ToDate(AText.Trim, AValue, False) or TryStrToDateTime(AText.Trim, AValue);
end;

{ 칸의 글자를 편집기에 넣는다. 모르는 컨트롤은 published 인 Text·Checked·Value·Caption 에서 처음 있는 것을 쓴다. }
procedure WriteCellEditor(AEditor: TControl; const AText: string; APickList: TStrings);
begin
  if AEditor is TComboBox then
  begin
    var LCombo := TComboBox(AEditor);
    LCombo.Items.Assign(APickList);
    { 목록에 없는 값도 보이게 한다 — 고르기 전용 콤보는 목록에 없는 글자를 보이지 못한다. }
    if (AText <> '') and (LCombo.Items.IndexOf(AText) < 0) then
    begin
      LCombo.Items.Insert(0, AText);
    end;

    LCombo.Text := AText;
  end
  else
  if AEditor is TSpinEdit then
  begin
    var LValue: TDecimal;
    if not TryReadNumber(AText, LValue) then
    begin
      LValue := 0;
    end;

    { 적힌 자릿수만큼 — 1.50 은 두 자리다 }
    var LNumber := AText.Trim;
    var LPoint := LNumber.LastIndexOfAny(['.', FormatSettings.DecimalSeparator]);
    { 앞서 정한 범위로 값이 잘리지 않게 넓혀 둔다. 좁히는 것은 OnCreateEditor 의 몫이다. }
    TSpinEdit(AEditor).DecimalPlaces := LNumber.Length - LPoint - 1;
    TSpinEdit(AEditor).Min := -MaxDouble;
    TSpinEdit(AEditor).Max := MaxDouble;
    TSpinEdit(AEditor).Value := LValue.ToDouble;
  end
  else
  if AEditor is TCustomEdit then
  begin
    TCustomEdit(AEditor).Text := AText;
  end
  else
  if AEditor is TMemo then
  begin
    TMemo(AEditor).Text := AText;
  end
  else
  if AEditor is TDateTimePicker then
  begin
    var LDate: TDateTime;
    if not ReadCellDate(AText, LDate) then
    begin
      LDate := System.SysUtils.Date;
    end;

    TDateTimePicker(AEditor).DateTime := LDate;
  end
  else
  if AEditor is TColorButton then
  begin
    var LColor: Integer;
    TColorButton(AEditor).Color := if IdentToColor(AText, LColor) or TryStrToInt(AText, LColor) then TColor(LColor) else clBlack;
  end
  else
  begin
    for var LName in ['Text', 'Checked', 'Value', 'Caption'] do
    begin
      if IsPublishedProp(AEditor, LName) then
      begin
        if LName = 'Checked' then
        begin
          SetOrdProp(AEditor, LName, Ord(SameText(AText, 'True')));
        end
        else
        begin
          SetPropValue(AEditor, LName, AText);
        end;

        Break;
      end;
    end;
  end;
end;

function ReadCellEditor(AEditor: TControl): string;
begin
  Result := '';
  if AEditor is TSpinEdit then
  begin
    Result := FloatToStrF(TSpinEdit(AEditor).Value, ffFixed, 18, TSpinEdit(AEditor).DecimalPlaces,
      TFormatSettings.Invariant);
  end
  else
  if AEditor is TCustomEdit then
  begin
    Result := TCustomEdit(AEditor).Text;
  end
  else
  if AEditor is TMemo then
  begin
    Result := TMemo(AEditor).Text;
  end
  else
  if AEditor is TDateTimePicker then
  begin
    Result := FormatDateTime('yyyy-mm-dd', TDateTimePicker(AEditor).DateTime);
  end
  else
  if AEditor is TColorButton then
  begin
    Result := ColorToString(TColorButton(AEditor).Color);
  end
  else
  begin
    for var LName in ['Text', 'Checked', 'Value', 'Caption'] do
    begin
      if IsPublishedProp(AEditor, LName) then
      begin
        if LName = 'Checked' then
        begin
          Exit(BoolToStr(GetOrdProp(AEditor, LName) <> 0, True));
        end;

        Exit(string(GetPropValue(AEditor, LName, True)));
      end;
    end;
  end;
end;

end.
