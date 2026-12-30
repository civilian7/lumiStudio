unit Vcl.TextEditor.Minimap.Indicator;

interface

uses
  System.Classes, Vcl.TextEditor.Types;

type
  TTextEditorMinimapIndicator = class(TPersistent)
  strict private
    FAlphaBlending: Byte;
    FOnChange: TNotifyEvent;
    FOptions: TTextEditorMinimapIndicatorOptions;
    FShaded: Boolean;
    procedure DoChange;
    procedure SetAlphaBlending(const AValue: Byte);
    procedure SetShaded(const AValue: Boolean);
  public
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
    procedure SetOption(const AOption: TTextEditorMinimapIndicatorOption; const AEnabled: Boolean);
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property AlphaBlending: Byte read FAlphaBlending write SetAlphaBlending default 96;
    property Options: TTextEditorMinimapIndicatorOptions read FOptions write FOptions default [];
    /// <summary>보이는 구간을 글자가 비치는 회색으로 또렷하게 칠합니다(VS Code 처럼). False 면 현재 줄 색으로 옅게 칠합니다.</summary>
    property Shaded: Boolean read FShaded write SetShaded default True;
  end;

implementation

constructor TTextEditorMinimapIndicator.Create;
begin
  inherited;

  FAlphaBlending := 96;
  FOptions := [];
  FShaded := True;
end;

procedure TTextEditorMinimapIndicator.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorMinimapIndicator) then
  with ASource as TTextEditorMinimapIndicator do
  begin
    Self.FAlphaBlending := FAlphaBlending;
    Self.FOptions := FOptions;
    Self.FShaded := FShaded;

    Self.DoChange;
  end
  else
    inherited Assign(ASource);
end;

procedure TTextEditorMinimapIndicator.SetOption(const AOption: TTextEditorMinimapIndicatorOption; const AEnabled: Boolean);
begin
  if AEnabled then
    Include(FOptions, AOption)
  else
    Exclude(FOptions, AOption);
end;

procedure TTextEditorMinimapIndicator.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTextEditorMinimapIndicator.SetShaded(const AValue: Boolean);
begin
  if FShaded <> AValue then
  begin
    FShaded := AValue;

    DoChange;
  end;
end;

procedure TTextEditorMinimapIndicator.SetAlphaBlending(const AValue: Byte);
begin
  if FAlphaBlending <> AValue then
  begin
    FAlphaBlending := AValue;

    DoChange;
  end;
end;

end.

