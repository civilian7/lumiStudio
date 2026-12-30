unit Icons.Main;

interface

{ makes the window and runs it }
procedure RunIcons;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils, System.Classes, System.UITypes, System.Math,
  Vcl.Forms, Vcl.Controls, Vcl.Dialogs, Vcl.Panel, Vcl.Labels, Vcl.Edit, Vcl.ComboBox, Vcl.Buttons,
  Vcl.Graphics, Vcl.Menus, Vcl.Clipbrd, Vcl.Svg, Vcl.Direct2D, Vcl.ColorButton, Vcl.ColorDialog, Vcl.StatusBar,
  Vcl.TablerIcons, Vcl.TablerIcons.Browser;
{$ENDREGION}

const
  CTitle = '아이콘 탐색기';
  CSizeItem = 'PNG %d';
  CColorHint = '복사하고 저장할 색';
  CCopyImage = '이미지 복사';
  CCopyName = '이름 복사';
  CCopySvg = 'SVG 복사';
  CSaveSvg = 'SVG 저장...';
  CSavePng = 'PNG 저장...';
  CCopied = '복사했습니다: %s';
  CSaved = '%d개를 저장했습니다: %s';
  CNoDatabase = '아이콘 데이터베이스가 없습니다: %s';

type
  { opens the colour dialog, any colour, instead of the palette of swatches }
  TDialogColorButton = class(TColorButton)
  private
    { the dialog's own colours, kept while the program runs }
    FCustom: TArray<TColor>;
  protected
    procedure DoClick; override;
  end;

  TIconsForm = class(TForm)
  private
    FCatalog: TTablerCatalog;
    FBrowser: TTablerBrowser;
    FStatus: TStatusBar;
    { the name of the icon under the mouse, as last shown: a message stays until the mouse goes to another }
    FHovered: string;
    FSize: TComboBox;
    FColor: TDialogColorButton;
    { the chosen colour, as #RRGGBB }
    function ColorText: string;
    function PngSize: Integer;
    function SvgOf(AIcon: TTablerIcon; const AColor: string): string;
    function PngOf(AIcon: TTablerIcon; ASize: Integer; const AColor: string): TBytes;
    procedure Save(APng: Boolean);
    procedure CopyNameClick(Sender: TObject);
    procedure CopySvgClick(Sender: TObject);
    { a picture, for programs that take no SVG }
    procedure CopyImageClick(Sender: TObject);
    procedure SaveSvgClick(Sender: TObject);
    procedure SavePngClick(Sender: TObject);
    procedure BrowserChange(Sender: TObject);
    procedure FormClosing(Sender: TObject; var Action: TCloseAction);
    procedure BrowserActivate(Sender: TObject; AIcon: TTablerIcon);
    procedure BrowserMenu(Sender: TObject; AMenu: TPopupMenu; const AIcons: TArray<TTablerIcon>);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure BuildControls;
  end;

procedure TDialogColorButton.DoClick;
begin
  var Picked := Color;
  if TColorDialog.Execute(Picked, FCustom) then
    Color := Picked;
end;

constructor TIconsForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  ScaleForCurrentDPI;
  BuildControls;
end;

destructor TIconsForm.Destroy;
begin
  inherited;
  FCatalog.Free;
end;

procedure TIconsForm.BuildControls;
begin
  Caption := CTitle;
  ClientWidth := ScaleValue(1120);
  ClientHeight := ScaleValue(680);
  Position := poScreenCenter;
  BorderStyle := bsSizeable;
  { smaller, the properties and the top bar no longer fit }
  Constraints.MinWidth := ScaleValue(960);
  Constraints.MinHeight := ScaleValue(660);

  FCatalog := TTablerCatalog.Create;
  FCatalog.Load(TablerDatabaseFile);

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  { messages at the left, the number of icons in its own section at the right }
  FStatus.Panels.Add.AutoWidth := True;
  var Count := FStatus.Panels.Add;
  Count.PanelAlign := spaRight;
  Count.Alignment := taRightJustify;
  Count.Width := ScaleValue(160);
  FStatus.SizeGrip := True;

  FBrowser := TTablerBrowser.Create(Self);
  FBrowser.Parent := Self;
  FBrowser.SetBounds(0, 0, ClientWidth, ClientHeight - FStatus.Height);
  FBrowser.Align := alClient;
  FBrowser.Build(FCatalog);

  FSize := TComboBox.Create(Self);
  for var Side in [16, 20, 24, 32, 48, 64, 128, 256, 512] do
    FSize.Items.Add(Format(CSizeItem, [Side]));
  FSize.ItemIndex := FSize.Items.IndexOf(Format(CSizeItem, [24]));
  FBrowser.AddTool(FSize, ScaleValue(100));
  FColor := TDialogColorButton.Create(Self);
  FColor.TextMode := ctmHex;
  FColor.Color := clBlack;
  FColor.Hint := CColorHint;
  FColor.ShowHint := True;
  FBrowser.AddTool(FColor, ScaleValue(130));
  FBrowser.OnChange := BrowserChange;
  FBrowser.OnActivate := BrowserActivate;
  FBrowser.OnMenu := BrowserMenu;
  { nothing shows the focus at the start: no caret, and the search box shows its hint. The pictures
    take it, which draw none }
  ActiveControl := FBrowser.Grid;
  OnClose := FormClosing;
  BrowserChange(nil);
end;

procedure TIconsForm.FormClosing(Sender: TObject; var Action: TCloseAction);
begin
  FBrowser.Flush;
end;

procedure TIconsForm.BrowserChange(Sender: TObject);
begin
  FStatus.Panels[1].Text := FBrowser.CountText;
  if FBrowser.HoverText <> FHovered then
  begin
    FHovered := FBrowser.HoverText;
    FStatus.Panels[0].Text := FHovered;
  end;
end;

{ a double click or Enter in the search box }
procedure TIconsForm.BrowserActivate(Sender: TObject; AIcon: TTablerIcon);
begin
  Clipboard.AsText := SvgOf(AIcon, ColorText);
  FStatus.Panels[0].Text := Format(CCopied, [AIcon.ItemName]);
end;

procedure TIconsForm.BrowserMenu(Sender: TObject; AMenu: TPopupMenu; const AIcons: TArray<TTablerIcon>);
begin
  if Length(AIcons) = 0 then
    Exit;
  var Copy := AMenu.AddItem(CCopySvg);
  Copy.Default := True;
  Copy.OnClick := CopySvgClick;
  AMenu.AddItem(CCopyImage).OnClick := CopyImageClick;
  AMenu.AddItem(CCopyName).OnClick := CopyNameClick;
  AMenu.AddItem(CSaveSvg).OnClick := SaveSvgClick;
  AMenu.AddItem(CSavePng).OnClick := SavePngClick;
end;

function TIconsForm.ColorText: string;
begin
  var Value := ColorToRGB(FColor.Color);
  Result := Format('#%.2X%.2X%.2X', [GetRValue(Value), GetGValue(Value), GetBValue(Value)]);
end;

{ black is left as currentColor, so that the SVG takes the colour of where it is put }
function TIconsForm.SvgOf(AIcon: TTablerIcon; const AColor: string): string;
begin
  Result := AIcon.Svg(FBrowser.Stroke);
  if AColor <> '#000000' then
    Result := Result.Replace('currentColor', AColor, [rfReplaceAll]);
end;

function TIconsForm.PngOf(AIcon: TTablerIcon; ASize: Integer; const AColor: string): TBytes;
begin
  var Value := StrToInt('$' + Copy(AColor, 2, 6));
  var Drawing := TSvgIcon.CreateFromSvg(AIcon.Svg(FBrowser.Stroke));
  try
    var Pixels: TArray<Cardinal>;
    if not Drawing.RenderBuffer(ASize, TColor(RGB((Value shr 16) and $FF, (Value shr 8) and $FF, Value and $FF)),
      Pixels) then
      Exit(nil);
    Result := EncodeBufferToPng(Pixels, ASize, ASize, True);
  finally
    Drawing.Free;
  end;
end;

procedure TIconsForm.CopyNameClick(Sender: TObject);
begin
  var Names := '';
  for var Icon in FBrowser.Chosen do
    Names := Names + (if Names = '' then '' else sLineBreak) + Icon.ItemName;
  if Names = '' then
    Exit;
  Clipboard.AsText := Names;
  FStatus.Panels[0].Text := Format(CCopied, [Names.Replace(sLineBreak, ', ', [rfReplaceAll])]);
end;

procedure TIconsForm.CopySvgClick(Sender: TObject);
begin
  var Color := ColorText;
  var Text := '';
  var Names := '';
  for var Icon in FBrowser.Chosen do
  begin
    Text := Text + SvgOf(Icon, Color) + sLineBreak;
    Names := Names + (if Names = '' then '' else ', ') + Icon.ItemName;
  end;
  if Text = '' then
    Exit;
  Clipboard.AsText := Trim(Text);
  FStatus.Panels[0].Text := Format(CCopied, [Names]);
end;

{ the clipboard gets the PNG, which keeps what is transparent, and a bitmap on white for programs that read only
  that }
procedure TIconsForm.CopyImageClick(Sender: TObject);
begin
  var Chosen := FBrowser.Chosen;
  if Chosen = nil then
    Exit;
  var Icon := Chosen[0];
  var Side := PngSize;
  var Png := PngOf(Icon, Side, ColorText);
  var Value := ColorToRGB(FColor.Color);
  var Drawing := TSvgIcon.CreateFromSvg(Icon.Svg(FBrowser.Stroke));
  var Pixels: TArray<Cardinal>;
  try
    if not Drawing.RenderBuffer(Side, TColor(Value), Pixels) then
      Exit;
  finally
    Drawing.Free;
  end;
  var Header := Default(TBitmapInfoHeader);
  Header.biSize := SizeOf(Header);
  Header.biWidth := Side;
  Header.biHeight := Side;
  Header.biPlanes := 1;
  Header.biBitCount := 32;
  Header.biCompression := BI_RGB;
  var Dib: TBytes;
  SetLength(Dib, SizeOf(Header) + Side * Side * 4);
  Move(Header, Dib[0], SizeOf(Header));
  for var Y := 0 to Side - 1 do
    for var X := 0 to Side - 1 do
    begin
      { the colours come multiplied by the alpha: white shows through what is left of it; rows are bottom-up }
      var Pixel := Pixels[(Side - 1 - Y) * Side + X];
      var Rest := 255 - (Pixel shr 24);
      PCardinal(@Dib[SizeOf(Header) + (Y * Side + X) * 4])^ := $FF000000 or
        ((((Pixel shr 16) and $FF) + Rest) shl 16) or ((((Pixel shr 8) and $FF) + Rest) shl 8) or
        ((Pixel and $FF) + Rest);
    end;
  Clipboard.Open;
  try
    Clipboard.Clear;
    Clipboard.SetBytes(TClipboard.RegisterFormat('PNG'), Png);
    Clipboard.SetBytes(CF_DIB, Dib);
  finally
    Clipboard.Close;
  end;
  FStatus.Panels[0].Text := Format(CCopied, [Icon.ItemName]);
end;

function TIconsForm.PngSize: Integer;
begin
  Result := StrToInt(FSize.Items[FSize.ItemIndex].Substring(4));
end;

{ one icon: the file named in the dialog. Several: each under its own name in that folder }
procedure TIconsForm.Save(APng: Boolean);
begin
  var Chosen := FBrowser.Chosen;
  var Color := ColorText;
  if Chosen = nil then
    Exit;
  var Extension := if APng then 'png' else 'svg';
  var Dialog := TSaveDialog.Create(Self);
  try
    Dialog.DefaultExt := Extension;
    Dialog.Filter := UpperCase(Extension) + '|*.' + Extension;
    Dialog.FileName := Chosen[0].ItemName + '.' + Extension;
    Dialog.Options := Dialog.Options + [ofOverwritePrompt];
    if not Dialog.Execute then
      Exit;
    var Folder := ExtractFilePath(Dialog.FileName);
    for var Icon in Chosen do
    begin
      var Target := if Length(Chosen) = 1 then Dialog.FileName else Folder + Icon.ItemName + '.' + Extension;
      var Bytes := if APng then PngOf(Icon, PngSize, Color)
        else TEncoding.UTF8.GetBytes(SvgOf(Icon, Color));
      var Stream := TFileStream.Create(Target, fmCreate);
      try
        if Length(Bytes) > 0 then
          Stream.WriteBuffer(Bytes[0], Length(Bytes));
      finally
        Stream.Free;
      end;
    end;
    FStatus.Panels[0].Text := Format(CSaved, [Length(Chosen), Folder]);
  finally
    Dialog.Free;
  end;
end;

procedure TIconsForm.SaveSvgClick(Sender: TObject);
begin
  Save(False);
end;

procedure TIconsForm.SavePngClick(Sender: TObject);
begin
  Save(True);
end;

procedure RunIcons;
begin
  if not FileExists(TablerDatabaseFile) then
  begin
    MessageDlg(Format(CNoDatabase, [TablerDatabaseFile]), mtError, [mbOK], 0);
    Exit;
  end;
  var Form: TIconsForm;
  Application.CreateForm(TIconsForm, Form);
  Application.Run;
end;

end.
