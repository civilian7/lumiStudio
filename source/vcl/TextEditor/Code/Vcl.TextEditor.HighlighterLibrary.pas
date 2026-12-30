/// <summary>
///   A library component for embedding highlighter (syntax highlighting) definitions in a DFM.
///   Each definition is a name plus the source JSON (TStrings), and is serialized to the form (.dfm)
///   as a TCollection. Applying it to an editor with Apply at run time loads the highlighter without
///   external files (through TTextEditorHighlighter.LoadFromJSON).
/// </summary>
unit Vcl.TextEditor.HighlighterLibrary;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.TextEditor;
{$ENDREGION}

type
  THighlighterLibrary = class;

  /// <summary>
  ///   A single highlighter definition. It is looked up by Name; JSON holds the source of the definition.
  ///   JSON is a published TStrings, so it is saved to and restored from the DFM as a multi-line string.
  /// </summary>
  THighlighterItem = class(TCollectionItem)
  private
    FJSON: TStrings;
    FName: string;
    procedure SetJSON(const AValue: TStrings);
  protected
    /// <summary>The name shown in the collection editor (= Name).</summary>
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>The name that identifies the definition (e.g. 'JavaScript'). Used by Find/Apply.</summary>
    property Name: string read FName write FName;

    /// <summary>Source JSON of the highlighter definition. Embedded in the DFM and loaded into the editor by Apply.</summary>
    property JSON: TStrings read FJSON write SetJSON;
  end;

  /// <summary>
  ///   A collection of THighlighterItem. Provides Add(name)/Find(name) and a typed default Items[].
  /// </summary>
  THighlighterItems = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): THighlighterItem;
  public
    constructor Create(AOwner: THighlighterLibrary);

    /// <summary>Adds a new definition and sets Name.</summary>
    /// <param name="AName">Definition name</param>
    /// <returns>The added THighlighterItem</returns>
    function Add(const AName: string = ''): THighlighterItem;

    /// <summary>Finds a definition by name (case-insensitive).</summary>
    /// <param name="AName">Definition name to find</param>
    /// <returns>The matching THighlighterItem; nil if there is none.</returns>
    function Find(const AName: string): THighlighterItem;

    property Items[AIndex: Integer]: THighlighterItem read GetItem; default;
  end;

  /// <summary>
  ///   A library that embeds named highlighter definitions in one place (a DFM). Apply applies them to an editor.
  ///   Use it to include highlighters in the executable or form without distributing external .json files.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  THighlighterLibrary = class(TComponent)
  private
    FItems: THighlighterItems;
    procedure SetItems(const AValue: THighlighterItems);
    function  IsItemsStored: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Finds a definition by name and applies it to the editor (loads the embedded JSON, no file needed).</summary>
    /// <param name="AEditor">Target editor. If nil, nothing happens.</param>
    /// <param name="AName">Name of the definition to apply</param>
    /// <returns>True if the definition was found and applied.</returns>
    function Apply(const AEditor: TCustomTextEditor; const AName: string): Boolean;

    /// <summary>Reads JSON from a file and adds it as a definition (for design and development convenience).</summary>
    /// <param name="AName">Definition name</param>
    /// <param name="AFileName">Path of the highlighter JSON file to read</param>
    /// <returns>The added THighlighterItem</returns>
    /// <exception cref="EFOpenError">Raised when the file cannot be opened</exception>
    function AddFromFile(const AName, AFileName: string): THighlighterItem;

    /// <summary>Adds a definition from a source JSON string.</summary>
    /// <param name="AName">Definition name</param>
    /// <param name="AJSON">Source JSON of the highlighter definition</param>
    /// <returns>The added THighlighterItem</returns>
    function AddFromJSON(const AName, AJSON: string): THighlighterItem;
  published
    /// <summary>Collection of highlighter definitions. Supports DFM streaming and the collection editor.</summary>
    property Items: THighlighterItems read FItems write SetItems stored IsItemsStored;
  end;

implementation

{$REGION 'THighlighterItem'}
constructor THighlighterItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FJSON := TStringList.Create;
end;

destructor THighlighterItem.Destroy;
begin
  FJSON.Free;

  inherited;
end;

procedure THighlighterItem.Assign(ASource: TPersistent);
begin
  if ASource is THighlighterItem then
  begin
    FName := THighlighterItem(ASource).FName;
    FJSON.Assign(THighlighterItem(ASource).FJSON);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

function THighlighterItem.GetDisplayName: string;
begin
  if FName <> '' then
  begin
    Result := FName;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure THighlighterItem.SetJSON(const AValue: TStrings);
begin
  FJSON.Assign(AValue);
end;
{$ENDREGION}

{$REGION 'THighlighterItems'}
constructor THighlighterItems.Create(AOwner: THighlighterLibrary);
begin
  inherited Create(AOwner, THighlighterItem);
end;

function THighlighterItems.Add(const AName: string): THighlighterItem;
begin
  Result := THighlighterItem(inherited Add);
  Result.Name := AName;
end;

function THighlighterItems.Find(const AName: string): THighlighterItem;
begin
  Result := nil;

  for var I := 0 to Count - 1 do
  begin
    if SameText(Items[I].Name, AName) then
    begin
      Result := Items[I];
      Exit;
    end;
  end;
end;

function THighlighterItems.GetItem(AIndex: Integer): THighlighterItem;
begin
  Result := THighlighterItem(inherited Items[AIndex]);
end;
{$ENDREGION}

{$REGION 'THighlighterLibrary'}
function THighlighterLibrary.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor THighlighterLibrary.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FItems := THighlighterItems.Create(Self);
end;

destructor THighlighterLibrary.Destroy;
begin
  FItems.Free;

  inherited;
end;

function THighlighterLibrary.AddFromFile(const AName, AFileName: string): THighlighterItem;
begin
  Result := FItems.Add(AName);
  Result.JSON.LoadFromFile(AFileName);
end;

function THighlighterLibrary.AddFromJSON(const AName, AJSON: string): THighlighterItem;
begin
  Result := FItems.Add(AName);
  Result.JSON.Text := AJSON;
end;

function THighlighterLibrary.Apply(const AEditor: TCustomTextEditor; const AName: string): Boolean;
begin
  Result := False;

  if not Assigned(AEditor) then
  begin
    Exit;
  end;

  var LItem := FItems.Find(AName);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  // 정의 원문을 에디터 하이라이터의 JSON 버퍼에 넣고 재구축(LoadFromJSON 은 빈 JSON 이면 무시).
  AEditor.Highlighter.JSON := LItem.JSON;
  AEditor.Highlighter.LoadFromJSON;
  Result := True;
end;

procedure THighlighterLibrary.SetItems(const AValue: THighlighterItems);
begin
  FItems.Assign(AValue);
end;
{$ENDREGION}

end.
