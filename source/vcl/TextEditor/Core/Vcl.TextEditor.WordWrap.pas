unit Vcl.TextEditor.WordWrap;

interface

uses
  System.Classes, Vcl.TextEditor.Glyph, Vcl.TextEditor.Types;

type
  /// <summary>Editor setting: wrapping long lines to the width of the editor.</summary>
  TTextEditorWordWrap = class(TPersistent)
  strict private
    FActive: Boolean;
    FIndicator: TTextEditorGlyph;
    FOnChange: TNotifyEvent;
    FWidth: TTextEditorWordWrapWidth;
    procedure DoChange;
    procedure SetActive(const AValue: Boolean);
    procedure SetIndicator(const AValue: TTextEditorGlyph);
    procedure SetOnChange(const AValue: TNotifyEvent);
    procedure SetWidth(const AValue: TTextEditorWordWrapWidth);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    property OnChange: TNotifyEvent read FOnChange write SetOnChange;
  published
    property Active: Boolean read FActive write SetActive default False;
    // Word wrap
    /// <summary>Glyph settings of the word wrap mark (arrow at the end of a continued row). Kept for compatibility,
    /// but D2D drawing does not draw the mark: changing the values does not change the screen.</summary>
    property Indicator: TTextEditorGlyph read FIndicator write SetIndicator;
    property Width: TTextEditorWordWrapWidth read FWidth write SetWidth default wwwPage;
  end;

implementation

uses
  System.UITypes;

constructor TTextEditorWordWrap.Create;
begin
  inherited;

  FActive := False;
  FIndicator := TTextEditorGlyph.Create;
  FWidth := wwwPage;
end;

destructor TTextEditorWordWrap.Destroy;
begin
  FIndicator.Free;

  inherited;
end;

procedure TTextEditorWordWrap.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorWordWrap) then
  with ASource as TTextEditorWordWrap do
  begin
    Self.FActive := FActive;
    Self.FWidth := FWidth;
    Self.FIndicator.Assign(FIndicator);

    Self.DoChange;
  end
  else
    inherited Assign(ASource);
end;

{ 주의: <b>표시 아이콘의 비트맵을 통째로 지웠다.</b> <c>CreateIndicatorBitmap</c>(<c>MoveTo/LineTo</c>
  스무 줄)은 2026-09-11에, 그것이 남긴 <c>FBitmap</c> 필드와 <c>FreeIndicatorBitmap</c> 은
  2026-09-15에 걷었다 — 뒤엣것은 <b>채우는 곳 없이 비우기만</b> 하고 있었고, 강조 정의를
  다시 읽을 때마다(<c>Highlighter.Import.JSON</c>) 「색이 바뀌었으니 비트맵을 버린다」며
  <b>없는 비트맵</b>을 버렸다. 표시가 필요해지면 <c>SvgIcons</c>(Vcl.Svg)에서 이름으로 가져다
  D2D 로 그린다 — 그쪽은 DPI·테마를 따라간다. }

procedure TTextEditorWordWrap.SetOnChange(const AValue: TNotifyEvent);
begin
  FOnChange := AValue;
  FIndicator.OnChange := AValue;
end;

procedure TTextEditorWordWrap.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTextEditorWordWrap.SetActive(const AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;

    DoChange;
  end;
end;

procedure TTextEditorWordWrap.SetIndicator(const AValue: TTextEditorGlyph);
begin
  FIndicator.Assign(AValue);
end;

procedure TTextEditorWordWrap.SetWidth(const AValue: TTextEditorWordWrapWidth);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;

    DoChange;
  end;
end;

end.
