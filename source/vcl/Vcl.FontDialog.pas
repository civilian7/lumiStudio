/// <summary>
///   Font selection dialog - own implementation instead of the system <c>ChooseFont</c>.
/// </summary>
/// <remarks>
///   <para>Layout and behavior follow the Windows standard font dialog: an input box + list pair for each of font,
///   style and size, effects (strikeout, underline, color) and a preview.</para>
///
///   <para>Warning: typing in the input box moves the list along, and picking from the list fills the input box -
///   this round trip is the core feel of the standard dialog, so it was not replaced with a combo box.</para>
///
///   <para>The reason for not using the system window is the same as for <see cref="Vcl.ColorDialog"/> - DWM only
///   changes the caption bar while comdlg32 draws the body, so the theme cannot be matched.</para>
/// </remarks>
unit Vcl.FontDialog;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Direct2D,   // TD2DCanvas - draws the preview itself
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.NumberEdit,
  Vcl.ListBox,
  Vcl.CheckControls,
  Vcl.ColorButton,
  Vcl.DialogFooter;
{$ENDREGION}

type
  /// <summary>Font selection dialog.</summary>
  TFontDialog = class(TReadyDialog)
  private
    FEditName: TEdit;
    FEditStyle: TEdit;
    FEditSize: TNumberEdit;
    FListName: TListBox;
    FListStyle: TListBox;
    FListSize: TListBox;
    FChkStrikeOut: TCheckBox;
    FChkUnderline: TCheckBox;
    FColorButton: TColorButton;
    FPreview: TPanel;
    FFooter: TDialogFooter;

    FFont: TFont;
    /// <summary>Keeps the input box update from echoing back when the list is selected from code.</summary>
    FUpdating: Boolean;

    procedure BuildContent;
    procedure LoadFontNames;
    /// <summary>Refills the list of styles and sizes the chosen font has.</summary>
    procedure ReloadStyleAndSize;
    /// <summary>Applies the current state to <see cref="FFont"/> and the preview.</summary>
    procedure ApplyToFont;
    /// <summary>Picks the closest item in the list by the text of the input box.</summary>
    procedure SelectByText(AList: TListBox; const AText: string);

    procedure DoNameEdit(ASender: TObject);
    procedure DoStyleEdit(ASender: TObject);
    procedure DoSizeEdit(ASender: TObject);
    procedure DoEffectClick(ASender: TObject);
    /// <summary>Draws the sample text in the chosen font as it is - including color, underline and strikeout.</summary>
    procedure DoPreviewPaint(ASender: TObject; AD2D: TD2DCanvas);
    procedure DoColorChange(ASender: TObject);
    procedure DoFooterClick(AButton: TDialogButton);
  protected
    procedure InitializeNewForm; override;
    procedure CreateControls; override;
  public
    destructor Destroy; override;

    /// <summary>Chooses a font.</summary>
    /// <param name="AFont">On entry the initial font; on OK it is filled with the chosen value.</param>
    /// <returns>True if one was chosen.</returns>
    class function Execute(AFont: TFont): Boolean; static;
  end;

resourcestring
  SFontDialogPreviewText = 'AaBbYyZz 다람쥐 헌 쳇바퀴에 타고파';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.Math,
  Winapi.Windows,
  Vcl.WinForms,
  System.Lang,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

const
  { 96DPI 기준 배치값 }
  CPad = 16;
  CGap = 8;
  CLabelH = 18;
  CEditH = 26;
  CListH = 120;
  CNameW = 220;
  CStyleW = 130;
  CSizeW = 70;

  { 크기 목록 — 트루타입은 아무 크기나 되지만 표준 창이 보여 주는 눈금과 같게 둔다. }
  CSizes: array[0..15] of Integer =
    (8, 9, 10, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 36, 48, 72);


{ TFontDialog }

procedure TFontDialog.InitializeNewForm;
begin
  inherited;

  Caption := SLangDef('font.dialog.title', '글꼴');
  FFont := TFont.Create;
end;

{ 주의: 화면은 여기서 짓는다 — <c>InitializeNewForm</c> 은 배율이 확정되기 전이다(그때 핸들이
  생기면 <c>CurrentPPI</c> 와 실제 스케일이 어긋난다). 여기서는 <c>Sc()</c> 가 정확하다. }
procedure TFontDialog.CreateControls;
begin
  inherited;

  BuildContent;
  LoadFontNames;
end;

destructor TFontDialog.Destroy;
begin
  FFont.Free;

  inherited;
end;

procedure TFontDialog.BuildContent;

  function Sc(AValue: Integer): Integer;
  begin
    Result := MulDiv(AValue, CurrentPPI, 96);
  end;

  function MakeLabel(AParent: TWinControl; const ACaption: string; AX, AY, AW: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := AParent;
    Result.SetBounds(AX, AY, AW, Sc(CLabelH));
    Result.Caption := ACaption;
  end;

  function MakeList(AParent: TWinControl; AX, AY, AW: Integer): TListBox;
  begin
    Result := TListBox.Create(Self);
    Result.Parent := AParent;
    Result.SetBounds(AX, AY, AW, Sc(CListH));
  end;

begin
  var LBody := TPanel.Create(Self);
  LBody.Parent := Self;
  LBody.Align := alClient;

  var LX := Sc(CPad);
  var LY := Sc(CPad);

  { ── 글꼴 / 스타일 / 크기 — 각각 입력칸 + 목록 ── }
  MakeLabel(LBody, SLangDef('font.name', '글꼴(&F):'), LX, LY, Sc(CNameW));

  var LStyleX := LX + Sc(CNameW + CGap);
  MakeLabel(LBody, SLangDef('font.style', '글꼴 스타일(&Y):'), LStyleX, LY, Sc(CStyleW));

  var LSizeX := LStyleX + Sc(CStyleW + CGap);
  MakeLabel(LBody, SLangDef('font.size', '크기(&S):'), LSizeX, LY, Sc(CSizeW));

  LY := LY + Sc(CLabelH + 2);

  FEditName := TEdit.Create(Self);
  FEditName.Parent := LBody;
  FEditName.SetBounds(LX, LY, Sc(CNameW), Sc(CEditH));
  FEditName.OnChange := DoNameEdit;

  FEditStyle := TEdit.Create(Self);
  FEditStyle.Parent := LBody;
  FEditStyle.SetBounds(LStyleX, LY, Sc(CStyleW), Sc(CEditH));
  FEditStyle.OnChange := DoStyleEdit;

  { 주의: TFont.Size 가 정수라 10.5 는 담지 못한다 — 105 나 11 로 바꾸지 않고 칸이 까닭을 알리고 확인을 막는다. }
  FEditSize := TNumberEdit.Create(Self);
  FEditSize.Parent := LBody;
  FEditSize.SetBounds(LSizeX, LY, Sc(CSizeW), Sc(CEditH));
  FEditSize.NumberKind := nkInteger;
  FEditSize.AllowNegative := False;
  FEditSize.AllowExpression := False;
  FEditSize.AllowCalculator := False;
  FEditSize.ShowClearButton := False;
  FEditSize.Alignment := taLeftJustify;
  FEditSize.OnChange := DoSizeEdit;

  LY := LY + Sc(CEditH + 4);

  FListName := MakeList(LBody, LX, LY, Sc(CNameW));
  FListStyle := MakeList(LBody, LStyleX, LY, Sc(CStyleW));
  FListSize := MakeList(LBody, LSizeX, LY, Sc(CSizeW));

  FListName.OnSelect := MapEvent(FListName,
    procedure(ASender: TObject; AIndex: Integer)
    begin
      if FUpdating or (AIndex < 0) then
      begin
        Exit;
      end;

      FUpdating := True;
      try
        FEditName.Text := FListName.Items[AIndex].Caption;
      finally
        FUpdating := False;
      end;

      ReloadStyleAndSize;
      ApplyToFont;
    end);

  FListStyle.OnSelect := MapEvent(FListStyle,
    procedure(ASender: TObject; AIndex: Integer)
    begin
      if FUpdating or (AIndex < 0) then
      begin
        Exit;
      end;

      FUpdating := True;
      try
        FEditStyle.Text := FListStyle.Items[AIndex].Caption;
      finally
        FUpdating := False;
      end;

      ApplyToFont;
    end);

  FListSize.OnSelect := MapEvent(FListSize,
    procedure(ASender: TObject; AIndex: Integer)
    begin
      if FUpdating or (AIndex < 0) then
      begin
        Exit;
      end;

      FUpdating := True;
      try
        FEditSize.Text := FListSize.Items[AIndex].Caption;
      finally
        FUpdating := False;
      end;

      ApplyToFont;
    end);

  LY := LY + Sc(CListH + CGap * 2);

  { ── 효과 ── }
  MakeLabel(LBody, SLangDef('font.effects', '효과'), LX, LY, Sc(CNameW));
  var LEffectY := LY + Sc(CLabelH + 2);

  FChkStrikeOut := TCheckBox.Create(Self);
  FChkStrikeOut.Parent := LBody;
  FChkStrikeOut.SetBounds(LX, LEffectY, Sc(CNameW), Sc(22));
  FChkStrikeOut.Caption := SLangDef('font.strikeout', '취소선(&K)');
  FChkStrikeOut.OnClick := DoEffectClick;

  FChkUnderline := TCheckBox.Create(Self);
  FChkUnderline.Parent := LBody;
  FChkUnderline.SetBounds(LX, LEffectY + Sc(26), Sc(CNameW), Sc(22));
  FChkUnderline.Caption := SLangDef('font.underline', '밑줄(&U)');
  FChkUnderline.OnClick := DoEffectClick;

  MakeLabel(LBody, SLangDef('font.color', '색(&C):'), LX, LEffectY + Sc(56), Sc(44));

  FColorButton := TColorButton.Create(Self);
  FColorButton.Parent := LBody;
  FColorButton.SetBounds(LX + Sc(48), LEffectY + Sc(52), Sc(CNameW - 48), Sc(26));
  FColorButton.OnChange := DoColorChange;

  { ── 미리보기 ── }
  MakeLabel(LBody, SLangDef('font.preview', '보기'), LStyleX, LY, Sc(CStyleW));

  FPreview := TPanel.Create(Self);
  FPreview.Parent := LBody;
  FPreview.SetBounds(LStyleX, LEffectY, Sc(CStyleW + CGap + CSizeW), Sc(78));
  FPreview.Border.Visible := True;
  FPreview.Border.Style := blsSolid;

  { 주의: 미리보기는 라벨을 얹지 않고 <b>직접 그린다</b>. 라벨은 글자색을 테마에서 가져오고
    (Font.Color 를 보지 않는다) 밑줄·취소선도 그릴 수 없다 — 고른 글꼴을 있는 그대로
    보여 주는 것이 이 상자의 존재 이유이므로 캔버스에 바로 그린다. }
  FPreview.OnPaint := DoPreviewPaint;

  { ── 푸터 ── }
  FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  FFooter.Parent := Self;
  FFooter.OnClick := DoFooterClick;
  { 틀린 크기로는 닫히지 않는다 }
  FFooter.BtnOK.Validates := True;

  ClientWidth := LSizeX + Sc(CSizeW + CPad);
  ClientHeight := LEffectY + Sc(78 + CPad) + FFooter.Height;
end;

procedure TFontDialog.LoadFontNames;
begin
  FListName.Items.Clear;

  { Screen.Fonts 는 이미 정렬돼 있다 — 그대로 넣는다. }
  for var I := 0 to Screen.Fonts.Count - 1 do
  begin
    FListName.Add(Screen.Fonts[I]);
  end;

  FListName.Invalidate;
end;

procedure TFontDialog.ReloadStyleAndSize;
begin
  var LPrevStyle := FEditStyle.Text;
  var LPrevSize := FEditSize.Text;

  FUpdating := True;
  try
    FListStyle.Items.Clear;
    FListStyle.Add(SLangDef('font.style.regular', '보통'));
    FListStyle.Add(SLangDef('font.style.italic', '기울임꼴'));
    FListStyle.Add(SLangDef('font.style.bold', '굵게'));
    FListStyle.Add(SLangDef('font.style.bolditalic', '굵은 기울임꼴'));
    FListStyle.Invalidate;

    FListSize.Items.Clear;
    for var LSize in CSizes do
    begin
      FListSize.Add(IntToStr(LSize));
    end;

    FListSize.Invalidate;
  finally
    FUpdating := False;
  end;

  { 고르고 있던 값이 새 목록에도 있으면 그대로 유지한다 — 글꼴만 바꿨는데 크기가
    초기화되면 비교하며 고르기가 어렵다. }
  SelectByText(FListStyle, LPrevStyle);
  SelectByText(FListSize, LPrevSize);
end;

procedure TFontDialog.SelectByText(AList: TListBox; const AText: string);
begin
  if AText = '' then
  begin
    Exit;
  end;

  var LExact := -1;
  var LPrefix := -1;

  for var I := 0 to AList.Items.Count - 1 do
  begin
    var LCaption := AList.Items[I].Caption;
    if SameText(LCaption, AText) then
    begin
      LExact := I;
      Break;
    end;

    if (LPrefix < 0) and StartsText(AText, LCaption) then
    begin
      LPrefix := I;
    end;
  end;

  var LIndex := LExact;
  if LIndex < 0 then
  begin
    LIndex := LPrefix;
  end;

  if LIndex < 0 then
  begin
    Exit;
  end;

  FUpdating := True;
  try
    AList.SelectedIndex := LIndex;
    AList.EnsureItemVisible(LIndex);
    AList.Invalidate;
  finally
    FUpdating := False;
  end;
end;

procedure TFontDialog.ApplyToFont;

  { 칸의 글이 목록 항목과 정확히 같지 않으면 목록이 강조한 항목을 쓴다 — 칸에 「Mal」 만 치면 목록은 「Malgun Gothic」 을
    강조하는데, 친 글자를 그대로 쓰면 없는 글꼴 이름이 되어 GDI 대체 글꼴이 나왔다(스타일 「굵」 도 보통이 됐다). }
  function Effective(AEdit: TEdit; AList: TListBox): string;
  begin
    Result := AEdit.Text;
    for var I := 0 to AList.Items.Count - 1 do
    begin
      if SameText(AList.Items[I].Caption, Result) then
      begin
        Exit(AList.Items[I].Caption);
      end;
    end;

    if (Result <> '') and (AList.SelectedIndex >= 0) and (AList.SelectedIndex < AList.Items.Count) then
    begin
      Result := AList.Items[AList.SelectedIndex].Caption;
    end;
  end;

begin
  var LName := Effective(FEditName, FListName);
  if LName <> '' then
  begin
    FFont.Name := LName;
  end;

  { 틀린 수를 치는 동안에는 앞의 크기 그대로다 }
  var LSize := FEditSize.ValueOr(0).ToDouble;
  if (LSize > 0) and (LSize <= High(SmallInt)) then
  begin
    FFont.Size := Round(LSize);
  end;

  var LStyle: TFontStyles := [];
  var LStyleText := Effective(FEditStyle, FListStyle);

  if SameText(LStyleText, SLangDef('font.style.bold', '굵게')) then
  begin
    LStyle := [fsBold];
  end
  else
  if SameText(LStyleText, SLangDef('font.style.italic', '기울임꼴')) then
  begin
    LStyle := [fsItalic];
  end
  else
  if SameText(LStyleText, SLangDef('font.style.bolditalic', '굵은 기울임꼴')) then
  begin
    LStyle := [fsBold, fsItalic];
  end;

  if FChkStrikeOut.Checked then
  begin
    Include(LStyle, fsStrikeOut);
  end;

  if FChkUnderline.Checked then
  begin
    Include(LStyle, fsUnderline);
  end;

  FFont.Style := LStyle;
  FFont.Color := FColorButton.Color;

  { 미리보기 다시 그리기 — 값은 DoPreviewPaint 가 FFont 에서 그때 읽는다. }
  FPreview.Invalidate;
end;

procedure TFontDialog.DoNameEdit(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  SelectByText(FListName, FEditName.Text);
  ApplyToFont;
end;

procedure TFontDialog.DoStyleEdit(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  SelectByText(FListStyle, FEditStyle.Text);
  ApplyToFont;
end;

procedure TFontDialog.DoSizeEdit(ASender: TObject);
begin
  if FUpdating then
  begin
    Exit;
  end;

  SelectByText(FListSize, FEditSize.Text);
  ApplyToFont;
end;

procedure TFontDialog.DoPreviewPaint(ASender: TObject; AD2D: TD2DCanvas);
begin
  if AD2D = nil then
  begin
    Exit;
  end;

  { 상자를 넘치지 않게 크기만 눌러 준다 — 나머지(이름·굵기·기울임·색·밑줄·취소선)는
    고른 그대로 보여야 한다. }
  var LSize := FFont.Size;
  if LSize > 28 then
  begin
    LSize := 28;
  end;

  AD2D.SetFont(FFont.Name, LSize, fsBold in FFont.Style, fsItalic in FFont.Style);

  var LColor := FFont.Color;
  if (LColor = clNone) or (LColor = clDefault) then
  begin
    LColor := Theme('text');
  end;

  AD2D.DrawTextRect(FPreview.ClientRect, SRes(@SFontDialogPreviewText), taCenter, LColor, 1.0, Sc(6), False,
    fsUnderline in FFont.Style, fsStrikeOut in FFont.Style);
end;

procedure TFontDialog.DoEffectClick(ASender: TObject);
begin
  ApplyToFont;
end;

procedure TFontDialog.DoColorChange(ASender: TObject);
begin
  ApplyToFont;
end;

procedure TFontDialog.DoFooterClick(AButton: TDialogButton);
begin
  if AButton = dbOK then
  begin
    ModalResult := mrOk;
  end
  else
  begin
    ModalResult := mrCancel;
  end;
end;

class function TFontDialog.Execute(AFont: TFont): Boolean;
begin
  if AFont = nil then
  begin
    Exit(False);
  end;

  var LDlg := TFontDialog.CreateNew(nil);
  try
    LDlg.FFont.Assign(AFont);

    LDlg.FUpdating := True;
    try
      LDlg.FEditName.Text := AFont.Name;
      LDlg.FEditSize.Text := IntToStr(AFont.Size);

      if [fsBold, fsItalic] * AFont.Style = [fsBold, fsItalic] then
      begin
        LDlg.FEditStyle.Text := SLangDef('font.style.bolditalic', '굵은 기울임꼴');
      end
      else
      if fsBold in AFont.Style then
      begin
        LDlg.FEditStyle.Text := SLangDef('font.style.bold', '굵게');
      end
      else
      if fsItalic in AFont.Style then
      begin
        LDlg.FEditStyle.Text := SLangDef('font.style.italic', '기울임꼴');
      end
      else
      begin
        LDlg.FEditStyle.Text := SLangDef('font.style.regular', '보통');
      end;

      LDlg.FChkStrikeOut.Checked := fsStrikeOut in AFont.Style;
      LDlg.FChkUnderline.Checked := fsUnderline in AFont.Style;
      LDlg.FColorButton.Color := AFont.Color;
    finally
      LDlg.FUpdating := False;
    end;

    LDlg.ReloadStyleAndSize;
    LDlg.SelectByText(LDlg.FListName, AFont.Name);
    LDlg.ApplyToFont;

    Result := LDlg.ShowModal = mrOk;
    if Result then
    begin
      AFont.Assign(LDlg.FFont);
    end;
  finally
    LDlg.Free;
  end;
end;

var
  FontDialogResStrings: array[0..0] of TResStringItem;

initialization
  FontDialogResStrings[0].Res := @SFontDialogPreviewText; FontDialogResStrings[0].Name := 'SFontDialogPreviewText';
  RegisterLangStrings('Vcl.FontDialog', FontDialogResStrings);

finalization
  UnregisterLangStrings(FontDialogResStrings);

end.
