unit Vcl.TextEditor.HighlightLine;

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  System.Classes, System.RegularExpressions, System.UITypes, Vcl.Graphics, Vcl.TextEditor.Types;

type
  TTextEditorHighlightLineItem = class(TCollectionItem)
  strict private
    FBackground: TColor;
    FForeground: TColor;
    FImported: Boolean;
    FOptions: TTextEditorHighlightLineItemOptions;
    FPattern: string;
    /// <summary>The compiled <see cref="Pattern"/>. Used only when <see cref="FRegExReady"/> is true.</summary>
    /// <remarks>
    ///   Warning: do not create a regular expression per line or per paint. This test runs visible lines ×
    ///    item count times every frame: calling <c>TRegEx.Create</c> there makes scrolling noticeably
    ///    stiff. It is rebuilt only when the pattern changes.
    /// </remarks>
    FRegEx: TRegEx;
    FRegExReady: Boolean;
    procedure SetPattern(const AValue: string);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
    procedure SetOption(const AOption: TTextEditorHighlightLineItemOption; const AEnabled: Boolean);
    /// <summary>Whether this line matches <see cref="Pattern"/>.</summary>
    /// <param name="AText">The text of one line.</param>
    /// <returns>True if it matches. False if the pattern is empty or the regular expression is invalid.</returns>
    /// <remarks>
    ///   Warning: an invalid pattern does not let an exception out: this test is called while
    ///   drawing. An exception there would leave the editor undrawn, which the user sees as "the text
    ///   disappeared". A pattern that cannot be understood is treated as matching no line.
    /// </remarks>
    function  Matches(const AText: string): Boolean;
    property Imported: Boolean read FImported write FImported;
  published
    property Background: TColor read FBackground write FBackground default TColors.SysNone;
    property Foreground: TColor read FForeground write FForeground default TColors.SysNone;
    property Options: TTextEditorHighlightLineItemOptions read FOptions write FOptions default TTextEditorDefaultOptions.HighlightLine;
    /// <summary>Regular expression compared against the whole line. If empty, no line matches.</summary>
    /// <remarks>Warning: turning on <c>hlIgnoreCase</c> ignores case. Changing the value discards the compiled one,
    ///   and it is rebuilt at the next test.</remarks>
    property Pattern: string read FPattern write SetPattern;
  end;

  /// <summary>Editor setting: the rules that color a whole line matching a pattern.</summary>
  TTextEditorHighlightLineItems = class(TOwnedCollection)
  protected
    function GetItem(const AIndex: Integer): TTextEditorHighlightLineItem;
    procedure SetItem(const AIndex: Integer; const AValue: TTextEditorHighlightLineItem);
  public
    function Add: TTextEditorHighlightLineItem;
    function Insert(const AIndex: Integer): TTextEditorHighlightLineItem;
    property Items[const AIndex: Integer]: TTextEditorHighlightLineItem read GetItem write SetItem;
  end;

  /// <summary>Editor setting: coloring whole lines that match a pattern.</summary>
  TTextEditorHighlightLine = class(TPersistent)
  strict private
    FActive: Boolean;
    FItems: TTextEditorHighlightLineItems;
    FMaxLineLength: Integer;
    FOwner: TPersistent;
    function GetItem(const AIndex: Integer): TTextEditorHighlightLineItem;
    function IsItemsStored: Boolean;
    procedure SetItems(const AValue: TTextEditorHighlightLineItems);
  protected
    function GetOwner: TPersistent; override;
  public
    constructor Create(const AOwner: TPersistent);
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>The first item that matches this line. <c>nil</c> if none.</summary>
    /// <param name="AText">The text of one line.</param>
    /// <remarks>
    ///   Warning: only the first one is returned: several items may match the same line, but there is only
    ///   one color. The order of the list is the priority.
    ///   Warning: if <see cref="Active"/> is off or the line is longer than <see cref="MaxLineLength"/>, it is not
    ///   compared: running a regular expression on a long line every frame makes scrolling heavy.
    /// </remarks>
    function  Find(const AText: string): TTextEditorHighlightLineItem;
    property Item[const AIndex: Integer]: TTextEditorHighlightLineItem read GetItem;
  published
    property Active: Boolean read FActive write FActive default False;
    property Items: TTextEditorHighlightLineItems read FItems write SetItems stored IsItemsStored;
    property MaxLineLength: Integer read FMaxLineLength write FMaxLineLength default 200;
  end;

implementation

uses
  System.SysUtils, Vcl.TextEditor.Language;

{ TTextEditorHighlightLineItem }

constructor TTextEditorHighlightLineItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FBackground := TColors.SysNone;
  FForeground := TColors.SysNone;
  FImported := False;
  FOptions := TTextEditorDefaultOptions.HighlightLine;
end;

procedure TTextEditorHighlightLineItem.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorHighlightLineItem) then
  with ASource as TTextEditorHighlightLineItem do
  begin
    Self.FBackground := FBackground;
    Self.FForeground := FForeground;
    Self.FOptions := FOptions;
    Self.FPattern := FPattern;
  end
  else
    inherited Assign(ASource);
end;

procedure TTextEditorHighlightLineItem.SetPattern(const AValue: string);
begin
  if FPattern = AValue then
    Exit;

  FPattern := AValue;
  FRegExReady := False;
end;

function TTextEditorHighlightLineItem.Matches(const AText: string): Boolean;
begin
  Result := False;

  if FPattern.IsEmpty then
    Exit;

  if not FRegExReady then
  begin
    var LOptions: TRegExOptions := [];

    if hlIgnoreCase in FOptions then
      Include(LOptions, roIgnoreCase);

    if hlMultiline in FOptions then
      Include(LOptions, roMultiLine);

    try
      FRegEx := TRegEx.Create(FPattern, LOptions);
    except
      on E: Exception do
      begin
        { 못 알아들은 패턴이다 — 빈 패턴과 같이 다뤄 아무 줄도 걸지 않는다. 다시 짓지 않도록
          준비됨으로 표시해 둔다(매 프레임 예외를 내는 것이 가장 나쁘다). }
        FPattern := '';
        FRegExReady := True;

        Exit;
      end;
    end;

    FRegExReady := True;
  end;

  try
    Result := FRegEx.IsMatch(AText);
  except
    on E: Exception do
    begin
      Result := False;
    end;
  end;
end;

procedure TTextEditorHighlightLineItem.SetOption(const AOption: TTextEditorHighlightLineItemOption; const AEnabled: Boolean);
begin
  if AEnabled then
    Include(FOptions, AOption)
  else
    Exclude(FOptions, AOption);
end;

function TTextEditorHighlightLineItem.GetDisplayName: string;
begin
  if FPattern.IsEmpty then
  begin
    Result := STextEditorHighlightLineItemUnnamed;
  end
  else
  begin
    Result := FPattern;
  end;
end;

{ TTextEditorHighlightLineCollection }

function TTextEditorHighlightLineItems.GetItem(const AIndex: Integer): TTextEditorHighlightLineItem;
begin
  Result := TTextEditorHighlightLineItem(inherited GetItem(AIndex));
end;

procedure TTextEditorHighlightLineItems.SetItem(const AIndex: Integer; const AValue: TTextEditorHighlightLineItem);
begin
  inherited SetItem(AIndex, AValue);
end;

function TTextEditorHighlightLineItems.Add: TTextEditorHighlightLineItem;
begin
  Result := TTextEditorHighlightLineItem(inherited Add);
end;

function TTextEditorHighlightLineItems.Insert(const AIndex: Integer): TTextEditorHighlightLineItem;
begin
  Result := Add;
  Result.Index := AIndex;
end;

{ TTextEditorHighlightLine }

constructor TTextEditorHighlightLine.Create(const AOwner: TPersistent);
begin
  inherited Create;

  FOwner := AOwner;
  FActive := False;
  FItems := TTextEditorHighlightLineItems.Create(Self, TTextEditorHighlightLineItem);
  FMaxLineLength := 200;
end;

destructor TTextEditorHighlightLine.Destroy;
begin
  FItems.Free;

  inherited Destroy;
end;

procedure TTextEditorHighlightLine.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorHighlightLine) then
  with ASource as TTextEditorHighlightLine do
  begin
    Self.FActive := FActive;
    Self.FItems.Assign(FItems);
    Self.FMaxLineLength := FMaxLineLength;
  end
  else
    inherited Assign(ASource);
end;

function TTextEditorHighlightLine.Find(const AText: string): TTextEditorHighlightLineItem;
begin
  Result := nil;

  if not FActive or (FItems.Count = 0) then
    Exit;

  if (FMaxLineLength > 0) and (AText.Length > FMaxLineLength) then
    Exit;

  for var LIndex := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems.Items[LIndex];

    if LItem.Matches(AText) then
      Exit(LItem);
  end;
end;

function TTextEditorHighlightLine.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

function TTextEditorHighlightLine.GetItem(const AIndex: Integer): TTextEditorHighlightLineItem;
begin
{$IFDEF TEXT_EDITOR_RANGE_CHECKS}
  if (AIndex < 0) or (AIndex > FItems.Count) then
    ListIndexOutOfBounds(AIndex);
{$ENDIF}
  Result := FItems.Items[AIndex];
end;

procedure TTextEditorHighlightLine.SetItems(const AValue: TTextEditorHighlightLineItems);
begin
  FItems.Assign(AValue);
end;

function TTextEditorHighlightLine.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

end.
