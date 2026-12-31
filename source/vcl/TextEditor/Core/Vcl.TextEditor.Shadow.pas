unit Vcl.TextEditor.Shadow;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes;
{$ENDREGION}

type
  /// <summary>The common implementation of the scroll and minimap edge shadow settings.
  ///   Descendant classes set only the default of <c>Visible</c> and use the rest of this class as is.</summary>
  TTextEditorShadow = class(TPersistent)
  strict private
    FAlphaBlending: Byte;
    FColor: TColor;
    FVisible: Boolean;
    FWidth: Integer;

    FOnChange: TNotifyEvent;
    procedure SetAlphaBlending(const AValue: Byte);
    procedure SetColor(const AValue: TColor);
    procedure SetVisible(const AValue: Boolean);
    procedure SetWidth(const AValue: Integer);
  strict protected
    procedure DoChange;
    /// <summary>Initial value of <c>Visible</c>. The minimap shadow redefines it as False.</summary>
    function  DefaultVisible: Boolean; virtual;
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;

    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property AlphaBlending: Byte read FAlphaBlending write SetAlphaBlending default 96;
    property Color: TColor read FColor write SetColor default TColors.Black;
    property Visible: Boolean read FVisible write SetVisible;
    property Width: Integer read FWidth write SetWidth default 8;
  end;

implementation

constructor TTextEditorShadow.Create;
begin
  inherited Create;

  FAlphaBlending := 96;
  FColor := TColors.Black;
  FVisible := DefaultVisible;
  FWidth := 8;
end;

procedure TTextEditorShadow.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorShadow) then
  begin
    var LSource := TTextEditorShadow(ASource);
    FAlphaBlending := LSource.FAlphaBlending;
    FColor := LSource.FColor;
    FVisible := LSource.FVisible;
    // Width 는 예전 복제본 두 곳 모두 빠져 있던 항목 — 통합하면서 함께 복사한다.
    FWidth := LSource.FWidth;

    DoChange;
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

function TTextEditorShadow.DefaultVisible: Boolean;
begin
  Result := True;
end;

procedure TTextEditorShadow.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TTextEditorShadow.SetAlphaBlending(const AValue: Byte);
begin
  if FAlphaBlending <> AValue then
  begin
    FAlphaBlending := AValue;
    DoChange;
  end;
end;

procedure TTextEditorShadow.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    DoChange;
  end;
end;

procedure TTextEditorShadow.SetVisible(const AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    DoChange;
  end;
end;

procedure TTextEditorShadow.SetWidth(const AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;
    DoChange;
  end;
end;

end.
