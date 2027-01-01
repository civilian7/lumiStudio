unit IdeToolPalette;

{ The IDE's tool palette (Delphi's Tool Palette / d7studio's Components view): the components the
  form files can name, under their palette pages (categories) that fold, a filter line on top that
  typing goes to (prefix matches first, * and ? masks, Backspace, Esc clears), a letter tile and the
  name per component, the recently used ones in bold.

  - A click picks a class: the next click on the form places it there (OnPick).
  - Enter or a double click adds it to the form at once (OnPlace).
  - Up/Down move, Left/Right fold and unfold a page, Home/End.
  - Sort: palette order, by name, or recently used first.

  Not a general tree: rows are pages and components only, and the keys and the filter are a
  palette's. IDE-only (the user's decision, docs\design\ide-implementation-plan.md). }

interface

uses
  Vcl.Base.Controls, System.UITypes, System.SysUtils, System.Classes, System.Types, System.Math, Winapi.Windows, Winapi.Messages,
  System.Generics.Collections, Vcl.WinControls, Vcl.Controls, Vcl.Direct2D, Vcl.ScrollControl, Vcl.Themes, Vcl.Svg;

type
  TIdePaletteSort = (psPalette, psName, psRecent, psMostUsed);

  TIdePaletteClassEvent = procedure(ASender: TObject; AClass: TClass) of object;
  TIdePaletteMenuEvent = procedure(ASender: TObject; AX, AY: Integer) of object;
  { a component dragged out of the palette and let go at a screen point }
  TIdePaletteDropEvent = procedure(ASender: TObject; AClass: TClass; const AScreenPoint: TPoint) of object;
  { a component template chosen to be placed (Delphi's Templates page) }
  TIdePaletteTemplateEvent = procedure(ASender: TObject; const AName: string) of object;
  TIdePaletteTemplatePredicate = function(const AName: string): Boolean of object;

  TIdeToolPalette = class(TScrollControl)
  public const
    { Delphi's name for it }
    FavoritesPage = 'Favorites';
    { the component templates' page (Delphi's), last }
    TemplatesPage = 'Templates';
  private type
    TRow = record
      IsPage: Boolean;
      Page: string;
      ItemClass: TClass;
      { a component template's row: its name (ItemClass nil) }
      Template: string;
    end;
  private
    FClasses: TArray<TClass>;
    FPages: TStringList;          // page names in palette order
    FFolded: TStringList;         // pages folded by the user
    FRecent: TStringList;         // class names, the last used first
    FCounts: TStringList;         // class name=times used
    FFavorites: TStringList;      // class names the user marked (Delphi's Favorites page, first)
    FHidden: TStringList;         // class names taken off the palette (Configure Palette)
    FTemplates: TStringList;      // the component templates' names (Component > Create Component Template)
    FTemplatePages: TStringList;  // a template's page: Name=Page (none: Templates)
    FTemplateIcons: TStringList;  // a template's icon, a component's: Name=ClassName
    FOnTemplate: TIdePaletteTemplateEvent;
    FOnMenu: TIdePaletteMenuEvent;
    { a drag out of the palette: the row pressed, where, and whether it moved far enough to be one }
    FPressedRow: Integer;
    { the last left press was on a component or a template, not on a page, the scroll bar or below the rows }
    FPressedItem: Boolean;
    FPressX, FPressY: Integer;
    FDragging: Boolean;
    FOnDrop: TIdePaletteDropEvent;
    FRows: TArray<TRow>;
    FSelected: Integer;
    { the marked component while its page is folded or the filter leaves it out: marked again when it is back }
    FOutOfSight: TClass;
    FFilter: string;
    FFilterLine: Boolean;
    FNonVisualOnly: Boolean;
    FIsNonVisualTemplate: TIdePaletteTemplatePredicate;
    FOnFilterChange: TNotifyEvent;
    FSort: TIdePaletteSort;
    FOnPick: TIdePaletteClassEvent;
    FOnPointer: TNotifyEvent;
    FOnPlace: TIdePaletteClassEvent;
    FIconOf: TFunc<TClass, string>;
    FDescriptionOf: TFunc<TClass, string>;
    { the components' icons, made once from their SVG (nil: none - a letter tile) }
    FIcons: TObjectDictionary<TClass, TSvgIcon>;
    function GetUsageText: string;
    procedure SetUsageText(const AValue: string);
    function GetRecentText: string;
    procedure SetRecentText(const AValue: string);
    function GetFavoritesText: string;
    procedure SetFavoritesText(const AValue: string);
    function GetHiddenText: string;
    procedure SetHiddenText(const AValue: string);
    procedure SetFilter(const AValue: string);
    procedure SetSort(AValue: TIdePaletteSort);
    procedure SetNonVisualOnly(AValue: Boolean);
    function TemplateAllowed(const AName: string): Boolean;
    function RowHeight: Integer;
    function FilterHeight: Integer;
    function RowAt(AY: Integer): Integer;
    function Matches(AClass: TClass; out APrefix: Boolean): Boolean;
    procedure Rebuild;
    procedure SelectRow(AIndex: Integer);
    { marks a row that does not wait to be placed; the one that did is given up }
    procedure MarkRow(AIndex: Integer);
    procedure RevealRow(AIndex: Integer);
    function GetSelectedClass: TClass;
    function GetSelectedTemplate: string;
    function GetTemplateNames: TArray<string>;
    { a template's icon: its component class's, nil none }
    function TemplateIcon(const AName: string): TSvgIcon;
    procedure SetTemplateNames(const AValue: TArray<string>);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure EnabledChanged; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DblClick; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;
    function ArrowKeysMoveSelection: Boolean; override;
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure SetFilterLine(AValue: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { the palette's components: their pages from APageOf ('' = Standard), their icons from AIconOf
      (SVG text, 24 units, one colour; '' or nil: a letter tile) }
    procedure SetClasses(const AClasses: TArray<TClass>; const APageOf: TFunc<TClass, string>;
      const AIconOf: TFunc<TClass, string> = nil);
    { a class was used (placed): it goes first among the recent ones }
    procedure Used(AClass: TClass);
    { what the list shows now: page rows as '[Page]', components by class name - for tests and the
      open API }
    function VisibleNames: TArray<string>;
    procedure FoldPage(const APage: string; AFolded: Boolean);
    { the pages (categories) in palette order, Favorites first when it has any }
    function PageNames: TArray<string>;
    { a page's components in palette order (the Favorites page: the favourites), the hidden ones left out (the palette
      bar shows them) }
    function PageClasses(const APage: string): TArray<TClass>;
    { a component's icon (nil: none - a letter tile) }
    function IconFor(AClass: TClass): TSvgIcon;
    { a component's icon as its SVG text ('' none): for another list that draws it (the Component List) }
    function IconSvgOf(AClass: TClass): string;
    { Delphi's Jump to Category: the page unfolded, its row chosen and shown }
    procedure JumpToPage(const APage: string);
    function IsFavorite(AClass: TClass): Boolean;
    { every component the palette was given, shown or not (Configure Palette lists them) }
    function AllClasses: TArray<TClass>;
    function IsHidden(AClass: TClass): Boolean;
    procedure SetHidden(AClass: TClass; AHidden: Boolean);
    procedure SetFavorite(AClass: TClass; AFavorite: Boolean);
    property Filter: string read FFilter write SetFilter;
    { the filter drawn on the palette's top line, typed into the list (True); False: an edit box of the host's shows
      and types it (OnFilterChange, HandleNavigationKey) }
    property FilterLine: Boolean read FFilterLine write SetFilterLine;
    { the filter changed (typed into the list, Esc, Backspace, or set) }
    property OnFilterChange: TNotifyEvent read FOnFilterChange write FOnFilterChange;
    { a key pressed in the host's filter box that moves in the list (Up, Down, Page Up/Down, Enter, Esc): True when
      the list took it }
    function HandleNavigationKey(AKey: Word): Boolean;
    property Sort: TIdePaletteSort read FSort write SetSort;
    property NonVisualOnly: Boolean read FNonVisualOnly write SetNonVisualOnly;
    property IsNonVisualTemplate: TIdePaletteTemplatePredicate read FIsNonVisualTemplate write FIsNonVisualTemplate;
    function AllowsClass(AClass: TClass): Boolean;
    property SelectedClass: TClass read GetSelectedClass;
    { a component's description (Vcl.FormFile.ComponentDescription): its row's tooltip, under its name }
    property DescriptionOf: TFunc<TClass, string> read FDescriptionOf write FDescriptionOf;
    { the tooltip of a row: a component's name and description; '' for a page or a template }
    function RowHint(AIndex: Integer): string;
    { the chosen row's component template ('' when it is not one) }
    property SelectedTemplate: string read GetSelectedTemplate;
    { the component templates, on the Templates page by name }
    property TemplateNames: TArray<string> read GetTemplateNames write SetTemplateNames;
    { a template's page (its own, after that page's components, or one after the pages) and icon (a component's
      class name; '' its letter) }
    procedure SetTemplateInfo(const AName, APage, AIconClass: string);
    function TemplatePage(const AName: string): string;
    { the templates' pages that are no components' page, in the templates' order }
    function TemplateOnlyPages: TArray<string>;
    { a template double clicked (or Enter): to be placed on the form }
    property OnTemplate: TIdePaletteTemplateEvent read FOnTemplate write FOnTemplate;
    property OnPick: TIdePaletteClassEvent read FOnPick write FOnPick;
    { Esc with no filter: the host goes back to selecting. }
    property OnPointer: TNotifyEvent read FOnPointer write FOnPointer;
    { No row is the chosen one. }
    procedure ClearSelection;
    { marks the row of a component chosen elsewhere (the palette bar, IDE Insight); OnPick is not called }
    procedure ShowChosen(AClass: TClass);
    property OnPlace: TIdePaletteClassEvent read FOnPlace write FOnPlace;
    { a right click: the palette's own menu (its sort), at the click in screen coordinates }
    property OnMenu: TIdePaletteMenuEvent read FOnMenu write FOnMenu;
    { Delphi's drag and drop onto the form: the component let go at a screen point }
    property OnDrop: TIdePaletteDropEvent read FOnDrop write FOnDrop;
    { what was used, for the next start: "TButton=12,TLabel=3" and the recent ones "TButton,TLabel" }
    property UsageText: string read GetUsageText write SetUsageText;
    property RecentText: string read GetRecentText write SetRecentText;
    { the favorites, kept with the IDE's settings }
    property FavoritesText: string read GetFavoritesText write SetFavoritesText;
    { the hidden ones, kept with the IDE's settings }
    property HiddenText: string read GetHiddenText write SetHiddenText;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

{ * and ? masks, case-insensitive }
function MaskMatches(const AMask, AText: string): Boolean;

  function MatchFrom(AMaskAt, ATextAt: Integer): Boolean;
  begin
    while AMaskAt <= Length(AMask) do
    begin
      case AMask[AMaskAt] of
        '*':
          begin
            for var Rest := ATextAt to Length(AText) + 1 do
              if MatchFrom(AMaskAt + 1, Rest) then
                Exit(True);
            Exit(False);
          end;
        '?':
          if ATextAt > Length(AText) then
            Exit(False);
      else
        if (ATextAt > Length(AText)) or (UpCase(AMask[AMaskAt]) <> UpCase(AText[ATextAt])) then
          Exit(False);
      end;
      Inc(AMaskAt);
      Inc(ATextAt);
    end;
    Result := ATextAt > Length(AText);
  end;

begin
  Result := MatchFrom(1, 1);
end;

{ TIdeToolPalette }

constructor TIdeToolPalette.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := True;
  FPages := TStringList.Create;
  FFolded := TStringList.Create;
  FRecent := TStringList.Create;
  FCounts := TStringList.Create;
  FFavorites := TStringList.Create;
  FHidden := TStringList.Create;
  FTemplates := TStringList.Create;
  FTemplatePages := TStringList.Create;
  FTemplateIcons := TStringList.Create;
  FIcons := TObjectDictionary<TClass, TSvgIcon>.Create([doOwnsValues]);
  FSelected := -1;
  FFilterLine := True;
  { the rows' tooltips: a component's description }
  ShowHint := True;
end;

function TIdeToolPalette.RowHint(AIndex: Integer): string;
begin
  Result := '';
  if (AIndex < 0) or (AIndex > High(FRows)) or FRows[AIndex].IsPage or not Assigned(FRows[AIndex].ItemClass) then
    Exit;
  var ItemClass := FRows[AIndex].ItemClass;
  var Description := if Assigned(FDescriptionOf) then FDescriptionOf(ItemClass) else '';
  Result := ItemClass.ClassName + (if Description <> '' then sLineBreak + Description else '');
end;

procedure TIdeToolPalette.CMHintShow(var AMsg: TCMHintShow);
begin
  var Row := RowAt(AMsg.HintInfo.CursorPos.Y);
  var Text := RowHint(Row);
  if Text = '' then
  begin
    inherited;
    Exit;
  end;
  AMsg.HintInfo.HintStr := Text;
  { the row's rectangle: moving to the next row asks again (the whole control would show this hint on every row) }
  var Top := FilterHeight + Row * RowHeight - ScrollTop;
  AMsg.HintInfo.CursorRect := Rect(0, Top, ClientWidth, Top + RowHeight);
  AMsg.HintInfo.ReshowTimeout := 0;
  AMsg.Result := 0;
end;

destructor TIdeToolPalette.Destroy;
begin
  FPages.Free;
  FFolded.Free;
  FCounts.Free;
  FRecent.Free;
  FFavorites.Free;
  FHidden.Free;
  FTemplates.Free;
  FTemplatePages.Free;
  FTemplateIcons.Free;
  FIcons.Free;
  inherited Destroy;
end;

function TIdeToolPalette.RowHeight: Integer;
begin
  Result := MulDiv(24, CurrentPPI, 96);
end;

function TIdeToolPalette.FilterHeight: Integer;
begin
  Result := if FFilterLine then MulDiv(28, CurrentPPI, 96) else 0;
end;

procedure TIdeToolPalette.SetFilterLine(AValue: Boolean);
begin
  if FFilterLine = AValue then
    Exit;
  FFilterLine := AValue;
  Invalidate;
end;

function TIdeToolPalette.HandleNavigationKey(AKey: Word): Boolean;
begin
  Result := Enabled and (AKey in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_RETURN, VK_ESCAPE]);
  if not Result then
    Exit;
  case AKey of
    VK_PRIOR: SelectRow(Max(FSelected - Max(1, (ClientHeight - FilterHeight) div RowHeight), 0));
    VK_NEXT: SelectRow(Min(FSelected + Max(1, (ClientHeight - FilterHeight) div RowHeight), High(FRows)));
  else
    var Key: Word := AKey;
    KeyDown(Key, []);
  end;
end;

function TIdeToolPalette.IconFor(AClass: TClass): TSvgIcon;
begin
  if FIcons.TryGetValue(AClass, Result) then
    Exit;
  Result := nil;
  if Assigned(FIconOf) then
  begin
    var Svg := FIconOf(AClass);
    if Svg <> '' then
      Result := SvgIconOf(Svg);
  end;
  FIcons.Add(AClass, Result);
end;

function TIdeToolPalette.IconSvgOf(AClass: TClass): string;
begin
  Result := if Assigned(FIconOf) then FIconOf(AClass) else '';
end;

procedure TIdeToolPalette.SetClasses(const AClasses: TArray<TClass>; const APageOf: TFunc<TClass, string>;
  const AIconOf: TFunc<TClass, string>);
begin
  FClasses := AClasses;
  FIconOf := AIconOf;
  FIcons.Clear;
  FPages.Clear;
  FPages.NameValueSeparator := #1;
  for var ItemClass in FClasses do
  begin
    var Page := APageOf(ItemClass);
    if Page = '' then
      Page := 'Standard';
    if FPages.IndexOf(Page) < 0 then
      FPages.Add(Page);
    FPages.Add(#1 + ItemClass.ClassName + #1 + Page);
  end;
  { the pages in Delphi's order (the ones it does not know after them, as they came) }
  var Known := ['Standard', 'Additional', 'Win32', 'System', 'Data Access', 'Data Controls', 'Dialogs'];
  var Ordered := TStringList.Create;
  try
    for var Page in Known do
      if FPages.IndexOf(Page) >= 0 then
        Ordered.Add(Page);
    for var Line in FPages do
      if Ordered.IndexOf(Line) < 0 then
        Ordered.Add(Line);
    FPages.Assign(Ordered);
  finally
    Ordered.Free;
  end;
  Rebuild;
end;

function PageOfIn(APages: TStringList; AClass: TClass): string;
begin
  Result := 'Standard';
  var Key := #1 + AClass.ClassName + #1;
  for var Line in APages do
    if Line.StartsWith(Key) then
      Exit(Copy(Line, Length(Key) + 1, MaxInt));
end;

function TIdeToolPalette.Matches(AClass: TClass; out APrefix: Boolean): Boolean;
begin
  APrefix := False;
  if FFilter = '' then
    Exit(True);
  var Name := AClass.ClassName;
  var Bare := if Name.StartsWith('T') then Copy(Name, 2, MaxInt) else Name;
  if (Pos('*', FFilter) > 0) or (Pos('?', FFilter) > 0) then
    Exit(MaskMatches(FFilter, Bare) or MaskMatches(FFilter, Name));
  APrefix := Bare.ToLower.StartsWith(FFilter.ToLower) or Name.ToLower.StartsWith(FFilter.ToLower);
  Result := APrefix or (Pos(FFilter.ToLower, Name.ToLower) > 0);
end;

function TIdeToolPalette.AllowsClass(AClass: TClass): Boolean;
begin
  Result := Assigned(AClass) and not IsHidden(AClass) and
    (not FNonVisualOnly or not AClass.InheritsFrom(Vcl.Base.Controls.TControl));
end;

function TIdeToolPalette.TemplateAllowed(const AName: string): Boolean;
begin
  Result := not FNonVisualOnly or (Assigned(FIsNonVisualTemplate) and FIsNonVisualTemplate(AName));
end;

procedure TIdeToolPalette.SetNonVisualOnly(AValue: Boolean);
begin
  if FNonVisualOnly = AValue then
    Exit;
  FNonVisualOnly := AValue;
  FPressedRow := -1;
  FDragging := False;
  Cursor := crDefault;
  Rebuild;
end;

procedure TIdeToolPalette.EnabledChanged;
begin
  inherited;
  if not Enabled then
  begin
    FPressedRow := -1;
    FDragging := False;
    Cursor := crDefault;
  end;
  Invalidate;
end;

procedure TIdeToolPalette.Rebuild;

  procedure AddClass(AClass: TClass);
  begin
    if not AllowsClass(AClass) then
      Exit;
    var Row := Default(TRow);
    Row.ItemClass := AClass;
    Row.Page := PageOfIn(FPages, AClass);
    FRows := FRows + [Row];
  end;

  function Ordered(const AList: TArray<TClass>): TArray<TClass>;
  begin
    Result := Copy(AList);
    if FSort = psPalette then
      Exit;
    for var Outer := 1 to High(Result) do
      for var Inner := Outer downto 1 do
      begin
        var Left := Result[Inner - 1];
        var Right := Result[Inner];
        var Swap := False;
        if FSort = psName then
          Swap := CompareText(Left.ClassName, Right.ClassName) > 0
        else if FSort = psMostUsed then
          { the most used first; equal ones keep palette order }
          Swap := StrToIntDef(FCounts.Values[Right.ClassName], 0) > StrToIntDef(FCounts.Values[Left.ClassName], 0)
        else
        begin
          { recent first, in the order they were used; the rest by palette order }
          var LeftAt := FRecent.IndexOf(Left.ClassName);
          var RightAt := FRecent.IndexOf(Right.ClassName);
          Swap := (RightAt >= 0) and ((LeftAt < 0) or (RightAt < LeftAt));
        end;
        if not Swap then
          Break;
        Result[Inner - 1] := Right;
        Result[Inner] := Left;
      end;
  end;

begin
  var Keep := GetSelectedClass;
  if Keep = nil then
    Keep := FOutOfSight;
  FRows := nil;
  if FFilter <> '' then
  begin
    { filtered: one flat list, the ones that start with the filter first }
    var Prefixed, Containing: TArray<TClass>;
    for var ItemClass in FClasses do
    begin
      var Prefix: Boolean;
      if Matches(ItemClass, Prefix) then
        if Prefix then
          Prefixed := Prefixed + [ItemClass]
        else
          Containing := Containing + [ItemClass];
    end;
    for var ItemClass in Ordered(Prefixed) do
      AddClass(ItemClass);
    for var ItemClass in Ordered(Containing) do
      AddClass(ItemClass);
    for var Name in FTemplates do
      if TemplateAllowed(Name) and (Pos(LowerCase(FFilter), LowerCase(Name)) > 0) then
      begin
        var TemplateRow := Default(TRow);
        TemplateRow.Template := Name;
        TemplateRow.Page := TemplatePage(Name);
        FRows := FRows + [TemplateRow];
      end;
  end
  else
  begin
    for var Page in PageNames do
    begin
      var Row := Default(TRow);
      Row.IsPage := True;
      Row.Page := Page;
      FRows := FRows + [Row];
      if FFolded.IndexOf(Page) >= 0 then
        Continue;
      var OnPage := PageClasses(Page);
      if Page <> FavoritesPage then
        OnPage := Ordered(OnPage);
      for var ItemClass in OnPage do
      begin
        var ComponentRow := Default(TRow);
        ComponentRow.ItemClass := ItemClass;
        ComponentRow.Page := Page;
        FRows := FRows + [ComponentRow];
      end;
      for var Name in FTemplates do
        if SameText(TemplatePage(Name), Page) and TemplateAllowed(Name) then
        begin
          var TemplateRow := Default(TRow);
          TemplateRow.Template := Name;
          TemplateRow.Page := Page;
          FRows := FRows + [TemplateRow];
        end;
    end;
  end;
  { the same component stays selected; else the first component }
  FSelected := -1;
  for var Index := 0 to High(FRows) do
    if not FRows[Index].IsPage and (FRows[Index].ItemClass <> nil) and ((FRows[Index].ItemClass = Keep) or ((Keep = nil) and (FFilter <> ''))) then
    begin
      FSelected := Index;
      Break;
    end;
  if (FSelected < 0) and (FFilter <> '') and (Length(FRows) > 0) then
    FSelected := 0;
  FOutOfSight := if FSelected < 0 then Keep else nil;
  SetContentSize(ClientWidth, FilterHeight + Length(FRows) * RowHeight);
  Invalidate;
end;

function TIdeToolPalette.PageClasses(const APage: string): TArray<TClass>;
begin
  Result := nil;
  for var ItemClass in FClasses do
  begin
    if not AllowsClass(ItemClass) then
      Continue;
    if APage = FavoritesPage then
    begin
      if FFavorites.IndexOf(ItemClass.ClassName) >= 0 then
        Result := Result + [ItemClass];
    end
    else if FPages.IndexOf(#1 + ItemClass.ClassName + #1 + APage) >= 0 then
      Result := Result + [ItemClass];
  end;
end;

function TIdeToolPalette.PageNames: TArray<string>;
begin
  Result := nil;
  if (FFavorites.Count > 0) and (not FNonVisualOnly or (Length(PageClasses(FavoritesPage)) > 0)) then
    Result := [FavoritesPage];
  for var Page in FPages do
  begin
    if Page.StartsWith(#1) then
      Continue;
    var Available := not FNonVisualOnly or (Length(PageClasses(Page)) > 0);
    if not Available then
      for var Name in FTemplates do
        if SameText(TemplatePage(Name), Page) and TemplateAllowed(Name) then
        begin
          Available := True;
          Break;
        end;
    if Available then
      Result := Result + [Page];
  end;
  Result := Result + TemplateOnlyPages;
end;

function TIdeToolPalette.TemplateOnlyPages: TArray<string>;
begin
  Result := nil;
  for var Name in FTemplates do
  begin
    if not TemplateAllowed(Name) then
      Continue;
    var Page := TemplatePage(Name);
    var Known := False;
    for var Have in FPages do
      Known := Known or (not Have.StartsWith(#1) and SameText(Have, Page));
    for var Have in Result do
      Known := Known or SameText(Have, Page);
    if not Known then
      Result := Result + [Page];
  end;
end;

procedure TIdeToolPalette.SetTemplateInfo(const AName, APage, AIconClass: string);
begin
  FTemplatePages.Values[AName] := APage;
  FTemplateIcons.Values[AName] := AIconClass;
  Rebuild;
end;

function TIdeToolPalette.TemplateIcon(const AName: string): TSvgIcon;
begin
  Result := nil;
  var ClassName_ := FTemplateIcons.Values[AName];
  if ClassName_ = '' then
    Exit;
  for var ItemClass in FClasses do
    if SameText(ItemClass.ClassName, ClassName_) then
      Exit(IconFor(ItemClass));
end;

function TIdeToolPalette.TemplatePage(const AName: string): string;
begin
  Result := Trim(FTemplatePages.Values[AName]);
  if Result = '' then
    Result := TemplatesPage;
end;

procedure TIdeToolPalette.JumpToPage(const APage: string);
begin
  if FFilter <> '' then
    SetFilter('');
  if FFolded.IndexOf(APage) >= 0 then
    FoldPage(APage, False);
  for var Index := 0 to High(FRows) do
    if FRows[Index].IsPage and (FRows[Index].Page = APage) then
    begin
      SelectRow(Index);
      RevealRow(Index);
      Exit;
    end;
end;

function TIdeToolPalette.IsFavorite(AClass: TClass): Boolean;
begin
  Result := Assigned(AClass) and (FFavorites.IndexOf(AClass.ClassName) >= 0);
end;

procedure TIdeToolPalette.SetFavorite(AClass: TClass; AFavorite: Boolean);
begin
  if (AClass = nil) or (IsFavorite(AClass) = AFavorite) then
    Exit;
  if AFavorite then
    FFavorites.Add(AClass.ClassName)
  else
    FFavorites.Delete(FFavorites.IndexOf(AClass.ClassName));
  Rebuild;
end;

function TIdeToolPalette.AllClasses: TArray<TClass>;
begin
  Result := Copy(FClasses);
end;

function TIdeToolPalette.IsHidden(AClass: TClass): Boolean;
begin
  Result := Assigned(AClass) and (FHidden.IndexOf(AClass.ClassName) >= 0);
end;

procedure TIdeToolPalette.SetHidden(AClass: TClass; AHidden: Boolean);
begin
  if (AClass = nil) or (IsHidden(AClass) = AHidden) then
    Exit;
  if AHidden then
    FHidden.Add(AClass.ClassName)
  else
    FHidden.Delete(FHidden.IndexOf(AClass.ClassName));
  Rebuild;
end;

function TIdeToolPalette.GetHiddenText: string;
begin
  Result := FHidden.CommaText;
end;

procedure TIdeToolPalette.SetHiddenText(const AValue: string);
begin
  FHidden.CommaText := AValue;
  Rebuild;
end;

function TIdeToolPalette.GetFavoritesText: string;
begin
  Result := FFavorites.CommaText;
end;

procedure TIdeToolPalette.SetFavoritesText(const AValue: string);
begin
  FFavorites.CommaText := AValue;
  Rebuild;
end;

function TIdeToolPalette.GetSelectedTemplate: string;
begin
  Result := if (FSelected >= 0) and (FSelected <= High(FRows)) then FRows[FSelected].Template else '';
end;

function TIdeToolPalette.GetTemplateNames: TArray<string>;
begin
  Result := nil;
  for var Name in FTemplates do
    Result := Result + [Name];
end;

procedure TIdeToolPalette.SetTemplateNames(const AValue: TArray<string>);
begin
  FTemplates.Clear;
  FTemplatePages.Clear;
  FTemplateIcons.Clear;
  for var Name in AValue do
    FTemplates.Add(Name);
  Rebuild;
end;

function TIdeToolPalette.VisibleNames: TArray<string>;
begin
  Result := nil;
  for var Row in FRows do
    Result := Result + [if Row.IsPage then '[' + Row.Page + ']' else if Row.Template <> '' then Row.Template else Row.ItemClass.ClassName];
end;

procedure TIdeToolPalette.FoldPage(const APage: string; AFolded: Boolean);
begin
  var At := FFolded.IndexOf(APage);
  if AFolded and (At < 0) then
    FFolded.Add(APage)
  else if not AFolded and (At >= 0) then
    FFolded.Delete(At);
  Rebuild;
end;

procedure TIdeToolPalette.SetFilter(const AValue: string);
begin
  if FFilter = AValue then
    Exit;
  FFilter := AValue;
  var Before := if FOutOfSight <> nil then FOutOfSight else GetSelectedClass;
  Rebuild;
  { the filter marks its first match: the component chosen by a click before is given up }
  if (Before <> nil) and (FSelected >= 0) and (GetSelectedClass <> Before) then
  begin
    var First := FSelected;
    FSelected := -1;
    MarkRow(First);
  end;
  RevealRow(FSelected);
  if Assigned(FOnFilterChange) then
    FOnFilterChange(Self);
end;

procedure TIdeToolPalette.SetSort(AValue: TIdePaletteSort);
begin
  FSort := AValue;
  Rebuild;
end;

procedure TIdeToolPalette.Used(AClass: TClass);
begin
  if AClass = nil then
    Exit;
  var At := FRecent.IndexOf(AClass.ClassName);
  if At >= 0 then
    FRecent.Delete(At);
  FRecent.Insert(0, AClass.ClassName);
  FCounts.Values[AClass.ClassName] := IntToStr(StrToIntDef(FCounts.Values[AClass.ClassName], 0) + 1);
  if FSort in [psRecent, psMostUsed] then
    Rebuild
  else
    Invalidate;
end;

function TIdeToolPalette.GetUsageText: string;
begin
  Result := FCounts.CommaText;
end;

procedure TIdeToolPalette.SetUsageText(const AValue: string);
begin
  FCounts.CommaText := AValue;
  Rebuild;
end;

function TIdeToolPalette.GetRecentText: string;
begin
  Result := FRecent.CommaText;
end;

procedure TIdeToolPalette.SetRecentText(const AValue: string);
begin
  FRecent.CommaText := AValue;
  Rebuild;
end;

function TIdeToolPalette.GetSelectedClass: TClass;
begin
  Result := if (FSelected >= 0) and (FSelected <= High(FRows)) and not FRows[FSelected].IsPage then
    FRows[FSelected].ItemClass else nil;
end;

function TIdeToolPalette.RowAt(AY: Integer): Integer;
begin
  if AY < FilterHeight then
    Exit(-1);
  Result := (AY - FilterHeight + ScrollTop) div RowHeight;
  if Result > High(FRows) then
    Result := -1;
end;

procedure TIdeToolPalette.RevealRow(AIndex: Integer);
begin
  if AIndex < 0 then
    Exit;
  var Top := AIndex * RowHeight;
  var Visible := ClientHeight - FilterHeight;
  if Top < ScrollTop then
    ScrollTop := Top
  else if Top + RowHeight > ScrollTop + Visible then
    ScrollTop := Top + RowHeight - Visible;
end;

procedure TIdeToolPalette.SelectRow(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(FRows)) then
    Exit;
  MarkRow(AIndex);
  RevealRow(AIndex);
end;

procedure TIdeToolPalette.MarkRow(AIndex: Integer);
begin
  { the row marked by a click is the one the form's next click places: a mark elsewhere ends that. OnPointer takes the
    mark away, so it comes first }
  if (AIndex <> FSelected) and Assigned(FOnPointer) then
    FOnPointer(Self);
  FSelected := AIndex;
  FOutOfSight := nil;
  Invalidate;
end;

procedure TIdeToolPalette.ShowChosen(AClass: TClass);
begin
  if GetSelectedClass = AClass then
    Exit;
  FSelected := -1;
  FOutOfSight := AClass;
  for var Index := 0 to High(FRows) do
    if (AClass <> nil) and (FRows[Index].ItemClass = AClass) then
    begin
      FSelected := Index;
      FOutOfSight := nil;
      RevealRow(Index);
      Break;
    end;
  Invalidate;
end;

procedure TIdeToolPalette.ClearSelection;
begin
  FSelected := -1;
  FOutOfSight := nil;
  Invalidate;
end;

function TIdeToolPalette.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

procedure TIdeToolPalette.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FPressedItem := False;
  if IsScrollBarHit(AX, AY) then
    Exit;
  { the right button: the row is chosen (the list's own MouseDown); the menu opens on its release (the context
    menu path, as Windows does): the palette's dock panel shows its menu }
  if AButton = mbRight then
  begin
    var RightRow := RowAt(AY);
    if (RightRow >= 0) and not FRows[RightRow].IsPage then
      MarkRow(RightRow);
    Exit;
  end;
  if CanFocus and not Focused then
    SetFocus;
  var Index := RowAt(AY);
  if Index < 0 then
    Exit;
  FPressedItem := not FRows[Index].IsPage;
  FPressedRow := if FRows[Index].IsPage or (FRows[Index].Template <> '') then -1 else Index;
  FPressX := AX;
  FPressY := AY;
  FDragging := False;
  if FRows[Index].IsPage then
    { a page row: fold or unfold it; the component chosen before stays chosen }
    FoldPage(FRows[Index].Page, FFolded.IndexOf(FRows[Index].Page) < 0)
  else if FRows[Index].ItemClass = nil then
    { a template is not placed by a click on the form }
    MarkRow(Index)
  else
  begin
    FSelected := Index;
    FOutOfSight := nil;
    Invalidate;
    if Assigned(FOnPick) then
      FOnPick(Self, FRows[Index].ItemClass);
  end;
end;

procedure TIdeToolPalette.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  { a few pixels with the button down: a drag (the pointer says so) }
  if (FPressedRow >= 0) and (ssLeft in AShift) and not FDragging and
    ((Abs(AX - FPressX) > 4) or (Abs(AY - FPressY) > 4)) then
  begin
    FDragging := True;
    Cursor := crDrag;
  end;
end;

procedure TIdeToolPalette.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  var Dropped := FDragging and (FPressedRow >= 0) and (FPressedRow <= High(FRows));
  var DroppedClass := if Dropped then FRows[FPressedRow].ItemClass else nil;
  FDragging := False;
  FPressedRow := -1;
  Cursor := crDefault;
  { let go outside the palette: the component goes there }
  if Dropped and ((AX < 0) or (AY < 0) or (AX >= Width) or (AY >= Height)) and Assigned(FOnDrop) then
  begin
    Used(DroppedClass);
    FOnDrop(Self, DroppedClass, ClientToScreen(Point(AX, AY)));
  end;
end;

procedure TIdeToolPalette.DblClick;
begin
  inherited;
  { on the scroll bar, a page or the room below the rows: not the marked component's }
  if not FPressedItem then
    Exit;
  var Picked := GetSelectedClass;
  if Assigned(Picked) and Assigned(FOnPlace) then
  begin
    Used(Picked);
    FOnPlace(Self, Picked);
  end
  else if (GetSelectedTemplate <> '') and Assigned(FOnTemplate) then
    FOnTemplate(Self, GetSelectedTemplate);
end;

procedure TIdeToolPalette.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_UP: SelectRow(Max(FSelected - 1, 0));
    VK_DOWN: SelectRow(Min(FSelected + 1, High(FRows)));
    VK_HOME: SelectRow(0);
    VK_END: SelectRow(High(FRows));
    VK_LEFT, VK_RIGHT:
      if (FSelected >= 0) and (FFilter = '') then
      begin
        var Page := FRows[FSelected].Page;
        FoldPage(Page, AKey = VK_LEFT);
        { on the page row after folding }
        for var Index := 0 to High(FRows) do
          if FRows[Index].IsPage and (FRows[Index].Page = Page) then
            SelectRow(Index);
      end;
    VK_RETURN:
      begin
        var Picked := GetSelectedClass;
        if Assigned(Picked) and Assigned(FOnPlace) then
        begin
          Used(Picked);
          FOnPlace(Self, Picked);
        end
        else if (GetSelectedTemplate <> '') and Assigned(FOnTemplate) then
          FOnTemplate(Self, GetSelectedTemplate);
      end;
    VK_ESCAPE:
      if FFilter <> '' then
        Filter := ''
      else if Assigned(FOnPointer) then
        FOnPointer(Self);
    VK_BACK:
      if FFilter <> '' then
        Filter := Copy(FFilter, 1, Length(FFilter) - 1);
  else
    Exit;
  end;
  AKey := 0;
end;

procedure TIdeToolPalette.KeyPress(var AKey: Char);
begin
  { typing goes to the filter }
  if (AKey >= ' ') and (AKey <> #127) then
  begin
    Filter := FFilter + AKey;
    AKey := #0;
  end;
end;

procedure TIdeToolPalette.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  SetContentSize(ClientWidth, FilterHeight + Length(FRows) * RowHeight);
  ACanvas.FillRect(ClientRect, Theme('bg'));
  var Row := RowHeight;
  var Pad := MulDiv(6, CurrentPPI, 96);
  var Tile := MulDiv(18, CurrentPPI, 96);
  var Right := ScrollViewportRect.Right;
  var Muted := Theme('text.secondary');
  var TextColor := if Enabled then Theme('text') else Muted;
  var Accent := Theme('accent');
  var FontName := Font.Name;
  var FontSize := Font.Size;

  { the rows under the filter line, scrolled }
  ACanvas.PushClip(Rect(0, FilterHeight, Right, ClientHeight));
  try
    for var Index := 0 to High(FRows) do
    begin
      var Top := FilterHeight + Index * Row - ScrollTop;
      if Top + Row < FilterHeight then
        Continue;
      if Top > ClientHeight then
        Break;
      var RowRect := Rect(0, Top, Right, Top + Row);
      if Enabled and (Index = FSelected) then
        ACanvas.FillRect(RowRect, Accent, if Focused then 0.22 else 0.12);
      if FRows[Index].IsPage then
      begin
        { the page: a chevron, its name in bold }
        var Folded := FFolded.IndexOf(FRows[Index].Page) >= 0;
        ACanvas.SetFont('Segoe Fluent Icons', FontSize * 0.75);
        ACanvas.DrawTextRect(Rect(Pad, Top, Pad + Tile, Top + Row), if Folded then #$E76C else #$E70D, taCenter, Muted, 1, 0);
        ACanvas.SetFont(FontName, FontSize, True);
        ACanvas.DrawTextRect(Rect(Pad + Tile + Pad, Top, Right, Top + Row), FRows[Index].Page, taLeftJustify, TextColor);
      end
      else
      begin
        { a component: its icon (SVG, in the text colour) or a letter tile, its name (bold when used lately) }
        var ItemClass := FRows[Index].ItemClass;
        var Name := if ItemClass = nil then FRows[Index].Template else ItemClass.ClassName;
        var TileLeft := Pad + Tile;
        var TileTop := Top + (Row - Tile) div 2;
        var Icon: TSvgIcon := if ItemClass = nil then TemplateIcon(FRows[Index].Template) else IconFor(ItemClass);
        if Assigned(Icon) then
          Icon.Draw(ACanvas, TileLeft, TileTop, Tile, TextColor)
        else
        begin
          var Letter := if Name.StartsWith('T') and (Length(Name) > 1) then Name[2] else Name[1];
          ACanvas.FillRoundRect(Rect(TileLeft, TileTop, TileLeft + Tile, TileTop + Tile), MulDiv(3, CurrentPPI, 96), Accent, 0.16);
          ACanvas.SetFont(FontName, FontSize * 0.85, True);
          ACanvas.DrawTextRect(Rect(TileLeft, TileTop, TileLeft + Tile, TileTop + Tile), Letter, taCenter, Accent, 1, 0);
        end;
        ACanvas.SetFont(FontName, FontSize, FRecent.IndexOf(Name) >= 0);
        ACanvas.DrawTextRect(Rect(TileLeft + Tile + Pad, Top, Right, Top + Row), Name, taLeftJustify, TextColor);
      end;
    end;
  finally
    ACanvas.PopClip;
  end;

  { the filter line on top: the magnifier and what was typed (none when the host's box shows it) }
  if not FFilterLine then
  begin
    PaintScrollBars(ACanvas);
    Exit;
  end;
  var FilterRect := Rect(0, 0, ClientWidth, FilterHeight);
  ACanvas.FillRect(FilterRect, Theme('bg'));
  ACanvas.DrawLine(0, FilterHeight - 1, ClientWidth, FilterHeight - 1, Theme('border'));
  ACanvas.SetFont('Segoe Fluent Icons', FontSize * 0.8);
  ACanvas.DrawTextRect(Rect(Pad, 0, Pad + Tile, FilterHeight), #$E721, taCenter, Muted, 1, 0);
  ACanvas.SetFont(FontName, FontSize);
  { only what was typed - no placeholder text }
  if FFilter <> '' then
    ACanvas.DrawTextRect(Rect(Pad + Tile + Pad, 0, ClientWidth, FilterHeight),
      Format('%s   (%d)', [FFilter, Length(FRows)]), taLeftJustify, TextColor);
  PaintScrollBars(ACanvas);
end;

function TIdeToolPalette.AutomationKind: TAutomationKind;
begin
  Result := akList;
end;

end.
