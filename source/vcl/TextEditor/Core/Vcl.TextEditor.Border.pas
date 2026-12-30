unit Vcl.TextEditor.Border;

interface

uses
  System.Classes, System.UITypes, Vcl.WinForms, Vcl.ToolWin, Vcl.TextEditor.Consts, Vcl.TextEditor.Glyph;

type
  /// <summary>Editor setting: the editor's frame: color, width, style and which edges.</summary>
  TTextEditorBorder = class(TPersistent)
  strict private
    FColor: TColor;
    FColoredEdges: TEdgeBorders;
    FOnChange: TNotifyEvent;
    FOnStyleChange: TNotifyEvent;
    FStyle: TBorderStyle;
    FWidth: Integer;
    procedure DoChange(const ASender: TObject);
    procedure DoStyleChange(const ASender: TObject);
    procedure SetColor(const AValue: TColor);
    procedure SetColoredEdges(const AValue: TEdgeBorders);
    procedure SetStyle(const AValue: TBorderStyle);
    procedure SetWidth(const AValue: Integer);
  public
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnStyleChange: TNotifyEvent read FOnStyleChange write FOnStyleChange;
  published
    property Color: TColor read FColor write SetColor default TColors.SysActiveBorder;
    property ColoredEdges: TEdgeBorders read FColoredEdges write SetColoredEdges default [];
    property Style: TBorderStyle read FStyle write SetStyle default bsSingle;
    property Width: Integer read FWidth write SetWidth default 0;
  end;

implementation

constructor TTextEditorBorder.Create;
begin
  inherited;

  FColor := TColors.SysActiveBorder;
  FColoredEdges := [];
  FStyle := bsSingle;
  FWidth := 0;
end;

procedure TTextEditorBorder.Assign(ASource: TPersistent);
begin
  if not (ASource is TTextEditorBorder) then
  begin
    inherited Assign(ASource);

    Exit;
  end;

  var LSource := TTextEditorBorder(ASource);

  // [SC] 테두리 스타일·칠할 변은 창 스타일(CreateParams)로 정해진다 — 필드만 바꾸고 DoChange 만 부르면 이미 만들어진
  //   창은 옛 테두리를 쥔 채 남는다. 나눈 둘째 칸이 그 꼴로 3D 테두리(WS_EX_CLIENTEDGE)를 달고, 크기를 바꿀 때마다
  //   그 칸만 깜빡였다(사용자 신고 2026-10-09). 세터와 같이 DoStyleChange 를 거쳐 창을 다시 만든다.
  var LStyleChanged := (FStyle <> LSource.FStyle) or (FColoredEdges <> LSource.FColoredEdges);

  FColor := LSource.FColor;
  FColoredEdges := LSource.FColoredEdges;
  FStyle := LSource.FStyle;
  FWidth := LSource.FWidth;

  DoChange(Self);

  if LStyleChanged then
  begin
    DoStyleChange(Self);
  end;
end;

procedure TTextEditorBorder.DoChange(const ASender: TObject);
begin
  if Assigned(FOnChange) then
    FOnChange(ASender);
end;

procedure TTextEditorBorder.DoStyleChange(const ASender: TObject);
begin
  if Assigned(FOnStyleChange) then
    FOnStyleChange(ASender);
end;

procedure TTextEditorBorder.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;

    DoChange(Self);
  end;
end;

procedure TTextEditorBorder.SetColoredEdges(const AValue: TEdgeBorders);
begin
  if FColoredEdges <> AValue then
  begin
    FColoredEdges := AValue;

    DoStyleChange(Self);
  end;
end;

procedure TTextEditorBorder.SetStyle(const AValue: TBorderStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;

    DoStyleChange(Self);
  end;
end;

procedure TTextEditorBorder.SetWidth(const AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;

    DoChange(Self);
  end;
end;

end.
