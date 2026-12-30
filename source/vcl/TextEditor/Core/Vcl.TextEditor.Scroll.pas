unit Vcl.TextEditor.Scroll;

interface

uses
  System.Classes, System.UITypes, Vcl.TextEditor.Glyph, Vcl.TextEditor.Scroll.Hint, Vcl.TextEditor.Scroll.Shadow, Vcl.TextEditor.Types;

const
  { Warning: <c>soAutoHide</c> is left out of the default: the convention of this repository is that an editor or memo
    is always visible as long as the content overflows (the "if AutoHide=False … editor/memo" comment of
    <c>TScrollController</c>, the behavior of <c>TMemo</c>). With it on, a read-only view that does not receive
    focus did not show the bar even though the content overflowed: the horizontal bar is at the very bottom, so one
    never even passes over it by chance.
    A host that wants an overlay can put it back into <c>Scroll.Options</c>. }
  TEXTEDITOR_DEFAULT_SCROLL_OPTIONS = [soAutoDisableScrollButtons, soShowVerticalScrollHint,
    soWheelClickMove];

type
  /// <summary>Editor setting: scrolling: which scroll bars show and how far past the text it goes.</summary>
  TTextEditorScroll = class(TPersistent)
  strict private
    FBars: System.UITypes.TScrollStyle;
    FClickPastEndOfFile: Boolean;
    FDragging: Boolean;
    FHint: TTextEditorScrollHint;
    FIndicator: TTextEditorGlyph;
    FOptions: TTextEditorScrollOptions;
    FPastEndOfFileLines: Integer;
    FShadow: TTextEditorScrollShadow;

    FOnChange: TNotifyEvent;

    procedure DoChange;
    procedure SetBars(const AValue: System.UITypes.TScrollStyle);
    procedure SetPastEndOfFileLines(const AValue: Integer);
    procedure SetHint(const AValue: TTextEditorScrollHint);
    procedure SetIndicator(const AValue: TTextEditorGlyph);
    procedure SetOnChange(const AValue: TNotifyEvent);
    procedure SetOptions(const AValue: TTextEditorScrollOptions);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;
    procedure SetOption(const AOption: TTextEditorScrollOption; const AEnabled: Boolean);

    property Dragging: Boolean read FDragging write FDragging;
    property OnChange: TNotifyEvent read FOnChange write SetOnChange;
  published
    property Bars: System.UITypes.TScrollStyle read FBars write SetBars default System.UITypes.TScrollStyle.ssBoth;
    /// <summary>
    ///   Whether clicking the empty area below the last line moves the cursor to the end of the document.
    ///   Default <c>True</c> (the old behavior). If <c>False</c>, a click there does nothing.
    /// </summary>
    /// <remarks>
    ///   Warning: in many documents "end of document" is also "far left". Text files usually end with a line
    ///   break, so the editor's real last line is empty and its end is column 1. So while looking at the
    ///   right side of long lines, clicking the empty area below drags the screen to the far left to show
    ///   the cursor, and the reading position is lost.
    ///   <para>Warning: on screens that leave empty space on purpose with <see cref="PastEndOfFileLines"/>,
    ///   that space is "breathing room", not part of the document, so it is better to do nothing on a click.</para>
    /// </remarks>
    property ClickPastEndOfFile: Boolean read FClickPastEndOfFile write FClickPastEndOfFile default True;
    property Hint: TTextEditorScrollHint read FHint write SetHint;
    property Indicator: TTextEditorGlyph read FIndicator write SetIndicator;
    property Options: TTextEditorScrollOptions read FOptions write SetOptions default TEXTEDITOR_DEFAULT_SCROLL_OPTIONS;
    /// <summary>
    ///   The number of lines to scroll further past the last line when <c>soPastEndOfFileMarker</c> is on.
    ///   <c>0</c> (default) means one screen.
    /// </summary>
    /// <remarks>
    ///   Warning: "one screen" is not always right. It is the convention of code editors (VS Code's
    ///   <c>scrollBeyondLastLine</c>), and on a screen with another panel drawing the same text beside it,
    ///   such as the side-by-side view of a Markdown editor, the ends of the two panels differ by one screen and
    ///   they look as if they are not showing the same place.
    ///   <para>Warning: going back to 0 makes the last line stick to the bottom of the window, which feels
    ///   cramped: so instead of "off or one screen", a number of lines can be set.</para>
    /// </remarks>
    property PastEndOfFileLines: Integer read FPastEndOfFileLines write SetPastEndOfFileLines default 0;
    property Shadow: TTextEditorScrollShadow read FShadow write FShadow;
  end;

implementation


constructor TTextEditorScroll.Create;
begin
  inherited;

  FClickPastEndOfFile := True;
  FDragging := False;
  FOptions := TEXTEDITOR_DEFAULT_SCROLL_OPTIONS;
  FPastEndOfFileLines := 0;
  FBars := System.UITypes.TScrollStyle.ssBoth;
  FHint := TTextEditorScrollHint.Create;
  FIndicator := TTextEditorGlyph.Create;
  FShadow := TTextEditorScrollShadow.Create;
end;

destructor TTextEditorScroll.Destroy;
begin
  FHint.Free;
  FIndicator.Free;
  FShadow.Free;

  inherited;
end;

procedure TTextEditorScroll.SetOnChange(const AValue: TNotifyEvent);
begin
  FOnChange := AValue;
  FShadow.OnChange := AValue;
end;

procedure TTextEditorScroll.SetBars(const AValue: System.UITypes.TScrollStyle);
begin
  if FBars <> AValue then
  begin
    FBars := AValue;

    DoChange;
  end;
end;

procedure TTextEditorScroll.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTextEditorScroll.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorScroll) then
  with ASource as TTextEditorScroll do
  begin
    Self.FBars := FBars;
    Self.FClickPastEndOfFile := FClickPastEndOfFile;
    Self.FHint.Assign(FHint);
    Self.FIndicator.Assign(FIndicator);
    Self.FShadow.Assign(FShadow);
    Self.FOptions := FOptions;
    Self.FPastEndOfFileLines := FPastEndOfFileLines;

    Self.DoChange;
  end
  else
    inherited Assign(ASource);
end;

procedure TTextEditorScroll.SetOption(const AOption: TTextEditorScrollOption; const AEnabled: Boolean);
begin
  if AEnabled then
    Include(FOptions, AOption)
  else
    Exclude(FOptions, AOption);
end;

procedure TTextEditorScroll.SetOptions(const AValue: TTextEditorScrollOptions);
begin
  if FOptions <> AValue then
  begin
    FOptions := AValue;

    DoChange;
  end;
end;

procedure TTextEditorScroll.SetPastEndOfFileLines(const AValue: Integer);
begin
  var LValue := AValue;

  if LValue < 0 then
    LValue := 0;

  if FPastEndOfFileLines <> LValue then
  begin
    FPastEndOfFileLines := LValue;

    DoChange;
  end;
end;

procedure TTextEditorScroll.SetHint(const AValue: TTextEditorScrollHint);
begin
  FHint.Assign(AValue);
end;

procedure TTextEditorScroll.SetIndicator(const AValue: TTextEditorGlyph);
begin
  FIndicator.Assign(AValue);
end;

end.
