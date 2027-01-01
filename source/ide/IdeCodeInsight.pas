unit IdeCodeInsight;

{ code insight: completion, declarations (go to, tips), parameter hints, symbols and units, class and block completion, code lens, override marks, references, metrics, name kinds, call and type hierarchy - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.TreeView, Vcl.ListBox, Vcl.Direct2D, Vcl.HintWindow, System.Types, System.UITypes,
  Insight.Outline, Insight.PropertyWords, Insight.Interfaces, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  IdeTypes;
{$ENDREGION}

type
  { a piece of code in one colour: from AStart (1), ALength characters }
  TCodeRun = record
    Start, Length: Integer;
    Color: System.UITypes.TColor;
    Bold: Boolean;
  end;

  { what a code list's rows have before the code: a changed line ("   12 - "), a place ("Unit1.pas(12): "), nothing }
  TCodeRowKind = (crCode, crChange, crPlace);

  { the rows of a dialog's list or tree drawn as Pascal, in the editor's colours and font (owned by the dialog) }
  TCodeRows = class(TComponent)
  private
    FEditor: TCodeEditor;
    FKind: TCodeRowKind;
    FShell: Vcl.WinForms.TWinForm;
    FRuns: TDictionary<string, TArray<TCodeRun>>;
    procedure DrawRow(ACanvas: TD2DCanvas; const ARect: TRect; const AText, AFontName: string; AFontSize: Integer);
    procedure ItemText(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean);
    procedure NodeText(ANode: TTreeNode; ACanvas: TD2DCanvas; const ARect: TRect; var ADone: Boolean);
  public
    constructor Create(AOwner: TComponent; AShell: Vcl.WinForms.TWinForm; AEditor: TCodeEditor; AKind: TCodeRowKind); reintroduce;
    destructor Destroy; override;
    procedure Attach(AList: TListBox); overload;
    procedure Attach(ATree: TTreeView); overload;
  end;

  TIdeCodeInsight = class
  private
    { the line (from 1) of the body of the routine or method ANode declares in AFileName's unit; 0 none }
    function BodyLineOf(const AFileName: string; ANode: TOutlineNode): Integer;
    { ACode as the hint window draws it: in code type, coloured as the editor colours it }
    function HighlightedCode(AEditor: TCodeEditor; const ACode: string): string;
    { an XML doc text (a summary, a parameter's) as the hint window draws it: <c> and the names it refers to as code }
    function XmlDocMarkup(AEditor: TCodeEditor; const AXml: string): string;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { Call Hierarchy / Type Hierarchy (d7studio's views): one tree, filled by the last of the two asked }
    HierarchyTree: TTreeView;
    { what the call hierarchy shows: the routine, callers or callees (its panel's menu switches) }
    HierarchyRoutine: string;
    HierarchyCallees: Boolean;
    { code metrics: each routine's lines and decisions (most complex first); the units' uses among themselves }
    MetricsTree: TTreeView;
    { the CSV rows of the last measure (Export), only what breaks a limit when MetricsOutsideOnly }
    MetricsRows: TArray<string>;
    MetricsOutsideOnly: Boolean;
    { names by kind for the editor's colours (upper case name=t type, r routine, f field or property): the
      editor and the text they were made for }
    NameKinds: TStringList;
    NameKindsEditor: TObject;
    { the routines of that editor's unit: their lines (1-based) and their parameters and locals (upper case) }
    LocalStarts, LocalStops: TArray<Integer>;
    LocalNames: TArray<TStringList>;
    { the code insight's outlines of the open and the project's units (parsed again only when changed) }
    Outlines: TOutlineCache;
    { the parameter hint over the caret }
    ParameterHintWindow: THintWindow;
    { the units a type may be in beyond the project's: unit name (lower case) -> its file, the project's folder and
      the platform's sources, found once; their outlines and the file times they were read at }
    UnitFiles: TDictionary<string, string>;
    UnitOutlines: TObjectDictionary<string, TOutline>;
    UnitOutlineTimes: TDictionary<string, Integer>;
    { those files' lines (for the comments over declarations): file (lower case) + '|' + its time -> lines }
    UnitLineCache: TDictionary<string, TArray<string>>;
    { the platform library's symbols (upper-case name -> units), read once }
    LibrarySymbols: TStringList;
    { View > Code Lens: the reference counts over the routines }
    EditorsCodeLens: Boolean;
    { View > Parameter Name Hints: a call's parameter names at its line's end }
    EditorsParameterNames: Boolean;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { Delphi's block completion: Enter after a begin (case ... of, record, class) that nothing closes below
      puts its end; under it at the same indent; True when it did }
    function CompleteBlockEnd(AEditor: TCodeEditor): Boolean;
    { Ctrl+Space: the editor's words and keywords, and the project's unit names, the component
      classes, the types and routines of the other open units }
    procedure CompletionExecute(const ASender: TObject; var AParams: TCompletionProposalParams);
    { the code insight's outlines the editor's text can see: its own, the other open units', the project's
      units' (from disk) - each parsed again only when changed }
    function KnownOutlines(AEditor: TCodeEditor): TArray<TOutline>;
    { Delphi's member completion after "X.": the members of X's type and its ancestors,
      "Name|kind and signature|description" (the description: the summary of the comment over it) }
    function MemberCompletions(AEditor: TCodeEditor; const AQualifier: string; ALine: Integer): TArray<string>;
    { a unit's outline by its name: the open text when it is open, else its file (the project's or the platform's);
      nil when no file is found }
    function UnitOutline(const AUnitName: string): TOutline;
    { a unit's lines by its name: the open text when it is open, else its file; nil when no file is found }
    function UnitLines(const AUnitName: string): TArray<string>;
    { what the comment over ANode (in AOutline's unit) says first, on one line and cut: its XML summary, else the
      comment's text; '' none (the completion list's description column) }
    function DeclarationSummary(AOutline: TOutline; ANode: TOutlineNode): string;
    { ATypeName in AStart's outlines, else in the units they use and those use (breadth first): the platform's
      classes too (TDBGrid and its ancestors); nil when not found }
    function FindTypeDeep(const ATypeName: string; const AStart: TArray<TOutline>; out AIn: TOutline): TOutlineNode;
    { Delphi's Find Declaration (Alt+Up): the declaration of the name at the caret - a type, routine,
      variable, constant, or X.Member through X's type and its ancestors; the unit's file and the place
      (line, column from 1), False when not found }
    function FindDeclaration(AEditor: TCodeEditor; const AFileName: string; out ATargetFile: string;
      out ALine, AColumn: Integer): Boolean;
    { the same for the name at APosition (the mouse's, a test's), the declaration's outline node too }
    function DeclarationAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out ATargetFile: string;
      out ALine, AColumn: Integer; out ANode: TOutlineNode): Boolean; overload;
    { with a parameter or local of the routine around APosition first (the nearest declared above it): ALocal, ANode
      nil then; ALocal.Name '' when the name is no local }
    function DeclarationAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out ATargetFile: string;
      out ALine, AColumn: Integer; out ANode: TOutlineNode; out ALocal: TLocalDeclaration): Boolean; overload;
    { Delphi's declaration tip: over a name, what it is (type, routine with its parameters, property, variable
      with its type) and where (unit, line) }
    function DeclarationTip(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
    { the same for the editor's hover (the hint window's markup): the declaration coloured as code, its XML doc in its
      parts - the summary, the parameters, the result, the remarks - with the code in it coloured too }
    function DeclarationTipHtml(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
    function OpenDeclarationAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): Boolean;
    procedure GoToDeclaration;
    { Delphi's parameter hint (Ctrl+Shift+Space, and after typing ( or ,): the routine or method the caret's
      call names, its parameters with the one the caret is in marked (in AMarked between ** **); False when
      the caret is in no known call }
    function ParameterHint(AEditor: TCodeEditor; out ASignature, AMarked: string; out AArgument: Integer): Boolean;
    procedure ShowParameterHint(AEditor: TCodeEditor);
    procedure HideParameterHint;
    { Delphi's Find Unit (Shift+Ctrl+A): the units that declare AName - the project's (their outlines) and
      the platform library's (lumi's symbol index, lib\win64\symbols.txt) }
    function UnitsDeclaring(AEditor: TCodeEditor; const AName: string): TArray<string>;
    { the outline of a file on the disk, read again only when it changed; nil when it cannot be read }
    function FileOutline(const AFileName: string): TOutline;
    { Delphi's Clean Uses: the units in the editor's uses clauses that nothing in it uses - a unit the index knows
      (a project unit, a library unit in symbols.txt) none of whose names the text has; a unit it does not know
      stays (it cannot tell) }
    function UnusedUnits(AEditor: TCodeEditor): TArray<string>;
    { Delphi's Find Symbol (Ctrl+T): the project's types, routines and members in one list ("TX.Member",
      "Routine", with the unit), filtered as typed; the chosen one's place }
    function ProjectSymbols(out APlaces: TArray<TCodePlace>): TArray<string>;
    procedure FindSymbolCommand;
    procedure ToggleDeclarationCommand;
    { Delphi's class completion (Shift+Ctrl+C) for the class at the caret (or whose method it is in): empty
      bodies for its methods without one; for properties, the F fields and Get/Set methods their read and
      write name and the class lacks; the methods of its interfaces it lacks, and the headings of those with
      another signature made the interface's. In an interface: the Get/Set methods its properties name. How
      many things were added }
    function CompleteClass(AEditor: TCodeEditor): Integer;
    { the class part of it (AClassName: the class completed, '' none) }
    function CompleteClassMembers(AEditor: TCodeEditor; out AClassName: string): Integer;
    { the types the editor's text can see (its unit's, the open and the project's units', the units they use):
      a name's declaration and its unit's lines (Insight.Interfaces) }
    function TypeFinder(AEditor: TCodeEditor): TTypeFinder;
    { Error Insight for interfaces: a class of the file that lacks its interfaces' methods or has one with
      another signature ('interface-gap'), an interface of the file that some class of the project implementing
      it does not match ('interface-implementers') }
    function InterfaceDiagnostics(AEditor: TCodeEditor; const AFileName: string): TArray<TDiagnostic>;
    function InterfaceDiagnosticsOf(AEditor: TCodeEditor; const AFileName: string; AOutline: TOutline): TArray<TDiagnostic>;
    { the project's classes implementing AInterface that lack or differ from its methods: their files and lines,
      and their names in ANames }
    function ImplementersBehind(AEditor: TCodeEditor; const AInterface: string; out ANames: TArray<string>): TArray<TCodePlace>;
    { the class whose declaration is at the line (0-based) given its interfaces' missing methods (and, with
      ACopyProperties, their properties); how many changes }
    function ImplementInterfacesAt(AEditor: TCodeEditor; ALine0: Integer; ACopyProperties: Boolean): Integer;
    { the interface at the line (0-based): every class of the project behind it brought in line (an open unit
      in its editor, the others on disk); how many classes }
    function UpdateImplementers(AEditor: TCodeEditor; ALine0: Integer): Integer;
    { a name chosen from the completion list that one other unit declares: that unit into uses (Delphi);
      not a member after a dot, nor a name this unit declares; the unit added, or '' }
    function CompletionUsesUnit(AEditor: TCodeEditor; const AKeyword: string): string;
    procedure CompletionInserted(const ASender: TObject; const AKeyword: string);
    { Code Lens over each routine of AEditor's unit: "N references" (whole-word uses of its name in the project's
      sources, its headers not counted), a click finds them; cleared when the view is off }
    procedure RefreshCodeLens(AEditor: TCodeEditor; const AFileName: string);
    { the override marks: the methods of the file's classes that override an ancestor's or a descendant overrides, at
      their declarations and implementations; a click: a menu to each of them and the type hierarchy }
    function OverrideMarks(AEditor: TCodeEditor; const AFileName: string): TArray<TOverrideMark>;
    procedure RefreshOverrideMarks(AEditor: TCodeEditor; const AFileName: string);
    procedure OverrideMarkClick(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint);
    { the hints at the end of each line that calls one of the project's routines: "Name(A, B)" - its parameters'
      names; cleared when the view is off }
    procedure RefreshParameterHints(AEditor: TCodeEditor; const AFileName: string);
    { how often AName is used as a whole word in ASources (routine header lines not counted) }
    function ReferenceCount(const ASources: TArray<TSourceText>; const AName: string): Integer;
    procedure RefreshMetrics;
    procedure ExportMetrics;
    { the kind of a name in this editor's unit and the units it knows: 't', 'r', 'f' or #0 }
    function NameKind(AEditor: TCodeEditor; const AName: string): Char;
    { ACode's pieces in the editor's colours, in order; nothing left out }
    function CodeRuns(AEditor: TCodeEditor; const ACode: string): TArray<TCodeRun>;
    { a parameter or local of the routine around this line (0-based) }
    function IsLocalName(AEditor: TCodeEditor; ALine: Integer; const AName: string): Boolean;
    { the routines that call AName and those that call them, or (ACallees) the ones it calls and they call }
    procedure ShowCallHierarchy(const AName: string; ACallees: Boolean = False);
    { AName's ancestors down to it, then the types derived from it (the project's classes and interfaces) }
    procedure ShowTypeHierarchy(const AName: string);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math, System.IOUtils, System.RegularExpressions, Vcl.Color, Vcl.Themes, Insight.Format, Vcl.Base.Dialogs, Insight.XmlDoc, Insight.Docs, Vcl.FormFile, Insight.Lexer, Insight.Scopes, Insight.Metrics, System.Lang, Vcl.Bar, IdeShell,
  IdeStrings, IdeMenus, IdeInsightApi, IdeFiles, LumiProjectFile, IdeToolPaths, LumiUses;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeCodeInsightShell = class helper for TIdeCodeInsight
    function Shell: TIdeShell; inline;
  end;

function TIdeCodeInsightShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeCodeInsight.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdeCodeInsight.NameKind(AEditor: TCodeEditor; const AName: string): Char;
begin
  Result := #0;
  if AEditor = nil then
    Exit;
  { made again for another editor, or after a change (EditorChanged lets it go) }
  if (NameKindsEditor <> AEditor) or (NameKinds = nil) then
  begin
    if NameKinds = nil then
    begin
      NameKinds := TStringList.Create;
      NameKinds.Sorted := True;
      NameKinds.Duplicates := dupIgnore;
    end;
    NameKinds.Clear;
    for var Outline in KnownOutlines(AEditor) do
    begin
      { a library unit (not open, not the project's) gives its types only: its members' names (Text, Name ...) would
        colour the same words everywhere }
      var IsLibrary := Assigned(UnitOutlines) and UnitOutlines.ContainsValue(Outline);
      for var TypeNode in Outline.Types do
      begin
        NameKinds.Add(UpperCase(TypeNode.Name) + '=t');
        if IsLibrary then
          Continue;
        for var Index := 0 to TypeNode.Count - 1 do
        begin
          var Member := TypeNode[Index];
          if Member.Kind = okMethod then
            NameKinds.Add(UpperCase(Member.Name) + '=r')
          else if Member.Kind in [okField, okProperty] then
            NameKinds.Add(UpperCase(Member.Name) + '=f');
        end;
      end;
      if IsLibrary then
        Continue;
      for var Index := 0 to Outline.Root.Count - 1 do
      begin
        var Node := Outline.Root[Index];
        if Node.Kind = okRoutine then
          NameKinds.Add(UpperCase(Copy(Node.Name, LastDelimiter('.', Node.Name) + 1, MaxInt)) + '=r');
      end;
    end;
    { the routines' own names: the parameters (in the heading's brackets), the var part, the inline vars }
    for var Names in LocalNames do
      Names.Free;
    LocalNames := nil;
    LocalStarts := nil;
    LocalStops := nil;
    var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
    var Own := ParseOutline(string.Join(#10, Lines));
    try
      for var Index := 0 to Own.Root.Count - 1 do
      begin
        var Body := Own.Root[Index];
        if (Body.Kind <> okRoutine) or (Body.EndLine <= Body.Line) then
          Continue;
        var Names := TStringList.Create;
        Names.Sorted := True;
        Names.Duplicates := dupIgnore;
        for var Local in RoutineLocals(Lines, Body.Line, Body.EndLine) do
          Names.Add(UpperCase(Local.Name));
        LocalStarts := LocalStarts + [Body.Line];
        LocalStops := LocalStops + [Body.EndLine];
        LocalNames := LocalNames + [Names];
      end;
    finally
      Own.Free;
    end;
    NameKindsEditor := AEditor;
  end;
  var At := NameKinds.IndexOfName(UpperCase(AName));
  if At >= 0 then
    Result := NameKinds.ValueFromIndex[At][1];
end;

function TIdeCodeInsight.IsLocalName(AEditor: TCodeEditor; ALine: Integer; const AName: string): Boolean;
begin
  Result := False;
  NameKind(AEditor, AName);
  { the innermost routine around the line }
  var Best := -1;
  for var Index := 0 to High(LocalStarts) do
    if (LocalStarts[Index] <= ALine + 1) and (LocalStops[Index] >= ALine + 1) and
      ((Best < 0) or (LocalStops[Index] - LocalStarts[Index] < LocalStops[Best] - LocalStarts[Best])) then
      Best := Index;
  Result := (Best >= 0) and (LocalNames[Best].IndexOf(UpperCase(AName)) >= 0);
end;

procedure TIdeCodeInsight.RefreshMetrics;
type
  TMeasured = record
    Name, ClassName: string;
    Line: Integer;
    Values: TRoutineMetrics;
  end;
begin
  var Limits := TMetricLimits.Default;
  var Invariant := TFormatSettings.Invariant;
  MetricsRows := ['unit,class,routine,line,lines,code lines,comment lines,parameters,complexity,nesting,' +
    'halstead length,halstead vocabulary,halstead volume,halstead difficulty,halstead effort,maintainability'];
  MetricsTree.RootNodes.BeginUpdate;
  var ClassBases := TStringList.Create;
  var UnitUses := TStringList.Create;
  try
    MetricsTree.RootNodes.Clear;
    if Shell.FFolder = '' then
      Exit;
    { the project's classes and their first base (lower case), its units' used units (',a,b,') }
    var AllFiles := Shell.SearchFiles('*.pas;*.fpr;*.dpr', Shell.FFolder);
    for var FileName in AllFiles do
    begin
      var Outline := Outlines.Outline(FileName, Shell.UnitText(FileName));
      for var TypeNode in Outline.Types do
        if TypeNode.Kind = okClass then
        begin
          var Detail := TypeNode.Detail;
          var Base := 'tobject';
          if (Pos('(', Detail) > 0) and (Pos(')', Detail) > Pos('(', Detail)) then
            Base := LowerCase(Trim(Copy(Detail, Pos('(', Detail) + 1, Pos(')', Detail) - Pos('(', Detail) - 1).Split([','])[0]));
          ClassBases.Values[LowerCase(TypeNode.Name)] := Base;
        end;
      var Used := ',';
      for var UsedUnit in Outline.UsedUnits do
        Used := Used + LowerCase(UsedUnit) + ',';
      UnitUses.Values[LowerCase(ChangeFileExt(ExtractFileName(FileName), ''))] := Used;
    end;
    for var FileName in AllFiles do
    begin
      var Lines := Shell.UnitText(FileName).Replace(#13#10, #10).Split([#10]);
      var Outline := Outlines.Outline(FileName, string.Join(#10, Lines));
      var Measured: TArray<TMeasured> := nil;
      for var Index := 0 to Outline.Root.Count - 1 do
      begin
        var Body := Outline.Root[Index];
        if (Body.Kind <> okRoutine) or (Body.EndLine <= Body.Line) then
          Continue;
        var Text := '';
        for var LineIndex := Body.Line - 1 to Min(Body.EndLine - 1, High(Lines)) do
          Text := Text + Lines[LineIndex] + #10;
        var Item: TMeasured;
        Item.Name := Body.Name;
        Item.ClassName := if Body.Name.Contains('.') then Copy(Body.Name, 1, Body.Name.LastIndexOf('.')) else '';
        Item.Line := Body.Line;
        Item.Values := MeasureRoutine(Text);
        Measured := Measured + [Item];
      end;
      if Measured = nil then
        Continue;
      { the most complex first }
      for var Outer := 1 to High(Measured) do
        for var Inner := Outer downto 1 do
        begin
          if Measured[Inner].Values.Complexity <= Measured[Inner - 1].Values.Complexity then
            Break;
          var Swap := Measured[Inner];
          Measured[Inner] := Measured[Inner - 1];
          Measured[Inner - 1] := Swap;
        end;
      var UnitName := ChangeFileExt(ExtractFileName(FileName), '');
      var TotalComplexity := 0;
      var TotalMaintainability := 0;
      var Shown := 0;
      for var Item in Measured do
      begin
        Inc(TotalComplexity, Item.Values.Complexity);
        Inc(TotalMaintainability, Item.Values.Maintainability);
        MetricsRows := MetricsRows + [Format('%s,%s,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%s,%s,%s,%d', [UnitName, Item.ClassName,
          Item.Name, Item.Line, Item.Values.Lines, Item.Values.CodeLines, Item.Values.CommentLines, Item.Values.Parameters,
          Item.Values.Complexity, Item.Values.Nesting, Item.Values.Length, Item.Values.Vocabulary,
          FormatFloat('0.0', Item.Values.Volume, Invariant), FormatFloat('0.0', Item.Values.Difficulty, Invariant),
          FormatFloat('0', Item.Values.Effort, Invariant), Item.Values.Maintainability])];
        if not MetricsOutsideOnly or OutsideLimits(Item.Values, Limits) then
          Inc(Shown);
      end;
      if Shown = 0 then
        Continue;
      var UnitNode := TTreeNode(MetricsTree.RootNodes.Add);
      { coupling: the units it uses, the project's units that use it }
      var OwnName := LowerCase(UnitName);
      var UsesCount := Length(UnitUses.Values[OwnName].Split([','], TStringSplitOptions.ExcludeEmpty));
      var UsedBy := 0;
      for var Index := 0 to UnitUses.Count - 1 do
        if (UnitUses.Names[Index] <> OwnName) and UnitUses.ValueFromIndex[Index].Contains(',' + OwnName + ',') then
          Inc(UsedBy);
      UnitNode.Text := Format(SRes(@SMetricsUnit), [ExtractFileName(FileName), Length(Lines), Length(Measured), TotalComplexity,
        TotalMaintainability div Length(Measured), UsesCount, UsedBy]);
      UnitNode.Hint := FileName;
      UnitNode.Tag := 1;
      { the classes in the order their most complex method comes }
      var ClassNodes := TStringList.Create;
      try
        for var Item in Measured do
        begin
          if MetricsOutsideOnly and not OutsideLimits(Item.Values, Limits) then
            Continue;
          var Parent := UnitNode;
          if Item.ClassName <> '' then
          begin
            var Known := ClassNodes.IndexOf(LowerCase(Item.ClassName));
            if Known >= 0 then
              Parent := TTreeNode(ClassNodes.Objects[Known])
            else
            begin
              var Methods := 0;
              var Weighted := 0;
              var Highest := 0;
              for var Other in Measured do
                if SameText(Other.ClassName, Item.ClassName) then
                begin
                  Inc(Methods);
                  Inc(Weighted, Other.Values.Complexity);
                  Highest := Max(Highest, Other.Values.Complexity);
                end;
              { inheritance: the steps to a base outside the project (it counts one: TObject's place), the project's classes
                whose first base it is }
              var Depth := 0;
              var Current := LowerCase(Item.ClassName);
              while (ClassBases.IndexOfName(Current) >= 0) and (Depth < 32) do
              begin
                Inc(Depth);
                Current := ClassBases.Values[Current];
              end;
              if Current <> 'tobject' then
                Inc(Depth);
              var Children := 0;
              for var Index := 0 to ClassBases.Count - 1 do
                if ClassBases.ValueFromIndex[Index] = LowerCase(Item.ClassName) then
                  Inc(Children);
              Parent := UnitNode.AddChild(Format(SRes(@SMetricsClass), [Item.ClassName, Methods, Weighted, Highest, Depth,
                Children]));
              Parent.Hint := FileName;
              Parent.Tag := Item.Line;
              ClassNodes.AddObject(LowerCase(Item.ClassName), Parent);
            end;
          end;
          var Shown_ := Item.Name.Substring(if Item.ClassName <> '' then Item.ClassName.Length + 1 else 0);
          var Node := Parent.AddChild(Format(SRes(@SMetricsRoutine), [Shown_, Item.Values.Complexity, Item.Values.Nesting,
            Item.Values.Lines, Item.Values.CodeLines, Item.Values.CommentLines, Item.Values.Parameters,
            Round(Item.Values.Volume), Item.Values.Difficulty, Item.Values.Maintainability]));
          Node.Hint := FileName;
          Node.Tag := Item.Line;
          { past a limit: bold, its class and unit too }
          if OutsideLimits(Item.Values, Limits) then
          begin
            Node.Bold := True;
            Parent.Bold := True;
            UnitNode.Bold := True;
          end;
        end;
      finally
        ClassNodes.Free;
      end;
    end;
  finally
    ClassBases.Free;
    UnitUses.Free;
    MetricsTree.RootNodes.EndUpdate;
  end;
end;

procedure TIdeCodeInsight.ExportMetrics;
begin
  if Length(MetricsRows) <= 1 then
    Exit;
  var SaveDialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
  try
    SaveDialog.DefaultExt := 'csv';
    SaveDialog.Filter := 'CSV (*.csv)|*.csv';
    if not SaveDialog.Execute(Shell.Handle) then
      Exit;
    TFile.WriteAllText(SaveDialog.FileName, string.Join(sLineBreak, MetricsRows) + sLineBreak, TEncoding.UTF8);
  finally
    SaveDialog.Free;
  end;
end;

procedure TIdeCodeInsight.ShowCallHierarchy(const AName: string; ACallees: Boolean);
var
  Sources: TArray<TSourceText>;
  Visited: TStringList;

  procedure AddCallers(AParent: TTreeNode; const ACallee: string; ADepth: Integer);
  begin
    if ADepth > 3 then
      Exit;
    var Callee := LastNamePart(ACallee);
    for var Source in Sources do
    begin
      var Lines := Source.Text.Replace(#13#10, #10).Split([#10]);
      var Outline := Outlines.Outline(Source.FileName, Source.Text);
      for var Index := 0 to Outline.Root.Count - 1 do
      begin
        var Routine := Outline.Root[Index];
        if (Routine.Kind <> okRoutine) or (Routine.EndLine <= Routine.Line) or
          SameText(LastNamePart(Routine.Name), Callee) or not BodyCalls(Lines, Routine.Line, Routine.EndLine, Callee) then
          Continue;
        var Node := AParent.AddChild(Routine.Name + '   ' + ExtractFileName(Source.FileName) + '(' +
          IntToStr(Routine.Line) + ')');
        Node.Hint := Source.FileName;
        Node.Tag := Routine.Line;
        Node.Expanded := True;
        if Visited.IndexOf(Routine.Name) < 0 then
        begin
          Visited.Add(Routine.Name);
          AddCallers(Node, Routine.Name, ADepth + 1);
        end;
      end;
    end;
  end;

  { the routines AName's body calls: of the project's routines, each named in it }
  procedure AddCallees(AParent: TTreeNode; const ACaller: string; ADepth: Integer);
  begin
    if ADepth > 3 then
      Exit;
    var Caller := LastNamePart(ACaller);
    for var Source in Sources do
    begin
      var Lines := Source.Text.Replace(#13#10, #10).Split([#10]);
      var Outline := Outlines.Outline(Source.FileName, Source.Text);
      for var Index := 0 to Outline.Root.Count - 1 do
      begin
        var Routine := Outline.Root[Index];
        if (Routine.Kind <> okRoutine) or (Routine.EndLine <= Routine.Line) or not SameText(LastNamePart(Routine.Name), Caller) then
          Continue;
        for var Other in Sources do
        begin
          var OtherOutline := Outlines.Outline(Other.FileName, Other.Text);
          for var OtherIndex := 0 to OtherOutline.Root.Count - 1 do
          begin
            var Called := OtherOutline.Root[OtherIndex];
            { each routine once (an implementation, not a unit's interface heading) }
            if (Called.Kind <> okRoutine) or (Called.EndLine <= Called.Line) or SameText(LastNamePart(Called.Name), Caller) or
              not BodyCalls(Lines, Routine.Line, Routine.EndLine, LastNamePart(Called.Name)) then
              Continue;
            var Node := AParent.AddChild(Called.Name + '   ' + ExtractFileName(Other.FileName) + '(' + IntToStr(Called.Line) + ')');
            Node.Hint := Other.FileName;
            Node.Tag := Called.Line;
            Node.Expanded := True;
            if Visited.IndexOf(Called.Name) < 0 then
            begin
              Visited.Add(Called.Name);
              AddCallees(Node, Called.Name, ADepth + 1);
            end;
          end;
        end;
      end;
    end;
  end;

begin
  HierarchyTree.RootNodes.Clear;
  HierarchyRoutine := AName;
  HierarchyCallees := ACallees;
  if AName = '' then
    Exit;
  Sources := Shell.ProjectArea.ProjectSources;
  Visited := TStringList.Create;
  try
    Visited.CaseSensitive := False;
    var Root := TTreeNode(HierarchyTree.RootNodes.Add);
    Root.Text := AName;
    Visited.Add(AName);
    if ACallees then
      AddCallees(Root, AName, 1)
    else
      AddCallers(Root, AName, 1);
    Root.Expanded := True;
  finally
    Visited.Free;
  end;
end;

procedure TIdeCodeInsight.ShowTypeHierarchy(const AName: string);
var
  Names, Files: TArray<string>;
  TypeLines: TArray<Integer>;
  Bases: TArray<TArray<string>>;

  function IndexOfType(const AType: string): Integer;
  begin
    for var Index := 0 to High(Names) do
      if SameText(Names[Index], AType) then
        Exit(Index);
    Result := -1;
  end;

  function NodeFor(AParent: TTreeNode; const AType: string): TTreeNode;
  begin
    if AParent = nil then
    begin
      Result := TTreeNode(HierarchyTree.RootNodes.Add);
      Result.Text := AType;
    end
    else
      Result := AParent.AddChild(AType);
    var At := IndexOfType(AType);
    if At >= 0 then
    begin
      Result.Text := AType + '   ' + ExtractFileName(Files[At]) + '(' + IntToStr(TypeLines[At]) + ')';
      Result.Hint := Files[At];
      Result.Tag := TypeLines[At];
    end;
    Result.Expanded := True;
  end;

  procedure AddDerived(AParent: TTreeNode; const AType: string; ADepth: Integer);
  begin
    if ADepth > 12 then
      Exit;
    for var Index := 0 to High(Names) do
      for var Base in Bases[Index] do
        if SameText(Base, AType) then
          AddDerived(NodeFor(AParent, Names[Index]), Names[Index], ADepth + 1);
  end;

begin
  HierarchyTree.RootNodes.Clear;
  if AName = '' then
    Exit;
  { every project type: its file, line, its bases (class(TBase, IX)) }
  for var Source in Shell.ProjectArea.ProjectSources do
    for var TypeNode in Outlines.Outline(Source.FileName, Source.Text).Types do
      if TypeNode.Kind in [okClass, okInterface] then
      begin
        var Detail := TypeNode.Detail;
        var Inside: TArray<string> := nil;
        if (Pos('(', Detail) > 0) and (Pos(')', Detail) > Pos('(', Detail)) then
          for var Base in Copy(Detail, Pos('(', Detail) + 1, Pos(')', Detail) - Pos('(', Detail) - 1).Split([',']) do
            Inside := Inside + [Trim(Base)];
        Names := Names + [TypeNode.Name];
        Files := Files + [Source.FileName];
        TypeLines := TypeLines + [TypeNode.Line];
        Bases := Bases + [Inside];
      end;
  { the ancestors, the farthest first (the first base of each) }
  var Chain: TArray<string> := [AName];
  var Current := AName;
  for var Depth := 1 to 12 do
  begin
    var At := IndexOfType(Current);
    if (At < 0) or (Length(Bases[At]) = 0) then
      Break;
    Current := Bases[At][0];
    Chain := [Current] + Chain;
  end;
  var Parent: TTreeNode := nil;
  for var TypeName in Chain do
    Parent := NodeFor(Parent, TypeName);
  AddDerived(Parent, AName, 1);
end;

function TIdeCodeInsight.ReferenceCount(const ASources: TArray<TSourceText>; const AName: string): Integer;
begin
  Result := 0;
  if AName = '' then
    Exit;
  var Lower := LowerCase(AName);
  for var Source in ASources do
    for var Line in Source.Text.Replace(#13, '').Split([#10]) do
    begin
      var Code := LowerCase(Line);
      var Head := TrimLeft(Code);
      if Head.StartsWith('procedure ') or Head.StartsWith('function ') or Head.StartsWith('constructor ') or
        Head.StartsWith('destructor ') or Head.StartsWith('class procedure ') or Head.StartsWith('class function ') then
        Continue;
      { not in a // comment or a string (enough for a count) }
      if Pos('//', Code) > 0 then
        Code := Copy(Code, 1, Pos('//', Code) - 1);
      var At := Pos(Lower, Code);
      while At > 0 do
      begin
        var Before := if At > 1 then Code[At - 1] else ' ';
        var After := if At + Length(Lower) <= Length(Code) then Code[At + Length(Lower)] else ' ';
        if not CharInSet(Before, ['a'..'z', '0'..'9', '_']) and not CharInSet(After, ['a'..'z', '0'..'9', '_']) and
          (Copy(Code, 1, At).CountChar('''') mod 2 = 0) then
          Inc(Result);
        At := Pos(Lower, Code, At + 1);
      end;
    end;
end;

procedure TIdeCodeInsight.RefreshParameterHints(AEditor: TCodeEditor; const AFileName: string);
begin
  if AEditor = nil then
    Exit;
  AEditor.ClearD2DInlineHints;
  if not EditorsParameterNames or not ',.pas,.fpr,.dpr,'.Contains(',' + LowerCase(ExtractFileExt(AFileName)) + ',') then
    Exit;
  { the project's routines with parameters: name=A, B, C }
  var Routines := TStringList.Create;
  try
    Routines.CaseSensitive := False;
    for var Source in Shell.ProjectArea.ProjectSources do
    begin
      var Outline := Outlines.Outline(Source.FileName, Source.Text);
      for var Index := 0 to Outline.Root.Count - 1 do
        if (Outline.Root[Index].Kind = okRoutine) and (Pos('(', Outline.Root[Index].Detail) > 0) then
          Routines.Values[LastNamePart(Outline.Root[Index].Name)] :=
            string.Join(', ', ParameterNamesOf(Outline.Root[Index].Detail));
    end;
    for var LineIndex := 0 to AEditor.Lines.Count - 1 do
    begin
      var Hint := ParameterHintOf(AEditor.Lines[LineIndex], Routines);
      if Hint <> '' then
        AEditor.AddD2DInlineHint(LineIndex, Hint);
    end;
  finally
    Routines.Free;
  end;
end;

function TIdeCodeInsight.OverrideMarks(AEditor: TCodeEditor; const AFileName: string): TArray<TOverrideMark>;
type
  TMethodAt = record
    TypeName, Name: string;
    IsOverride: Boolean;
    Place: TCodePlace;
  end;
begin
  Result := nil;
  if not ',.pas,.fpr,.dpr,'.Contains(',' + LowerCase(ExtractFileExt(AFileName)) + ',') then
    Exit;
  { the classes of the project (this file as it is in its editor): each one's first base, its methods }
  var TypeNames, TypeBases: TArray<string>;
  { and each one's kind and the names after its first base (the interfaces a class names) }
  var TypeKinds: TArray<TOutlineKind> := nil;
  var TypeInterfaces: TArray<TArray<string>> := nil;
  var Methods: TArray<TMethodAt> := nil;
  var Sources := Shell.ProjectArea.ProjectSources;
  var Seen := False;
  for var Index := 0 to High(Sources) do
    if SameText(Sources[Index].FileName, AFileName) then
    begin
      Sources[Index].Text := AEditor.Text;
      Seen := True;
    end;
  if not Seen then
  begin
    var Own: TSourceText;
    Own.FileName := AFileName;
    Own.Text := AEditor.Text;
    Sources := Sources + [Own];
  end;
  for var Source in Sources do
  begin
    var Lines := Source.Text.Replace(#13#10, #10).Split([#10]);
    var Outline := Outlines.Outline(Source.FileName, Source.Text);
    for var TypeNode in Outline.Types do
    begin
      var Detail := TypeNode.Detail;
      var Base := '';
      if (Pos('(', Detail) > 0) and (Pos(')', Detail) > Pos('(', Detail)) then
        Base := Trim(Copy(Detail, Pos('(', Detail) + 1, Pos(')', Detail) - Pos('(', Detail) - 1).Split([','])[0]);
      TypeNames := TypeNames + [TypeNode.Name];
      TypeBases := TypeBases + [Base];
      TypeKinds := TypeKinds + [TypeNode.Kind];
      var AllBases := Insight.Interfaces.TypeBases(TypeNode.Detail);
      { the names after the first base }
      TypeInterfaces := TypeInterfaces + [Copy(AllBases, 1, MaxInt)];
      for var Member := 0 to TypeNode.Count - 1 do
        if TypeNode[Member].Kind = okMethod then
        begin
          var Method: TMethodAt;
          Method.TypeName := TypeNode.Name;
          Method.Name := TypeNode[Member].Name;
          var Heading := if (TypeNode[Member].Line >= 1) and (TypeNode[Member].Line <= Length(Lines)) then
            LowerCase(Lines[TypeNode[Member].Line - 1]) else '';
          Method.IsOverride := Heading.Contains('override;') or Heading.Contains('override ');
          Method.Place.FileName := Source.FileName;
          Method.Place.Line := TypeNode[Member].Line;
          Method.Place.Column := TypeNode[Member].Column;
          Methods := Methods + [Method];
        end;
    end;
  end;
  var BaseOf := function(const AType: string): string
    begin
      Result := '';
      for var Index := 0 to High(TypeNames) do
        if SameText(TypeNames[Index], AType) then
          Exit(TypeBases[Index]);
    end;
  var MethodOf := function(const AType, AName: string): Integer
    begin
      Result := -1;
      for var Index := 0 to High(Methods) do
        if SameText(Methods[Index].TypeName, AType) and SameText(Methods[Index].Name, AName) then
          Exit(Index);
    end;
  { does AType descend from AAncestor (through the first bases) }
  var Descends := function(const AType, AAncestor: string): Boolean
    begin
      Result := False;
      var Current := BaseOf(AType);
      for var Depth := 1 to 16 do
      begin
        if Current = '' then
          Exit;
        if SameText(Current, AAncestor) then
          Exit(True);
        Current := BaseOf(Current);
      end;
    end;
  var KindOf := function(const AType: string; out AKind: TOutlineKind): Boolean
    begin
      Result := False;
      for var Index := 0 to High(TypeNames) do
        if SameText(TypeNames[Index], AType) then
        begin
          AKind := TypeKinds[Index];
          Exit(True);
        end;
    end;
  { the project's interfaces a class implements: the ones it and its ancestors name, and those they descend from }
  var InterfacesOf := function(const AClass: string): TArray<string>
    begin
      Result := nil;
      var Pending: TArray<string> := nil;
      var Current := AClass;
      for var Depth := 1 to 16 do
      begin
        if Current = '' then
          Break;
        for var Index := 0 to High(TypeNames) do
          if SameText(TypeNames[Index], Current) and (TypeKinds[Index] = okClass) then
            Pending := Pending + TypeInterfaces[Index];
        Current := BaseOf(Current);
      end;
      while Length(Pending) > 0 do
      begin
        var Name := Pending[0];
        Delete(Pending, 0, 1);
        var Kind: TOutlineKind;
        if not KindOf(Name, Kind) or (Kind <> okInterface) then
          Continue;
        var Seen := False;
        for var Known in Result do
          if SameText(Known, Name) then
            Seen := True;
        if Seen then
          Continue;
        Result := Result + [Name];
        var Parent := BaseOf(Name);
        if Parent <> '' then
          Pending := Pending + [Parent];
      end;
    end;
  var Outline := Outlines.Outline(AFileName, AEditor.Text);
  for var Method in Methods do
  begin
    if not SameText(Method.Place.FileName, AFileName) then
      Continue;
    var Mark := Default(TOverrideMark);
    var MethodKind: TOutlineKind;
    KindOf(Method.TypeName, MethodKind);
    { a class's method: the interface methods it implements }
    if MethodKind = okClass then
      for var InterfaceName in InterfacesOf(Method.TypeName) do
      begin
        var At := MethodOf(InterfaceName, Method.Name);
        if At >= 0 then
        begin
          Mark.Implements := Mark.Implements + [Methods[At].TypeName + '.' + Methods[At].Name];
          Mark.ImplementsPlaces := Mark.ImplementsPlaces + [Methods[At].Place];
        end;
      end
    { an interface's method: the classes' methods implementing it }
    else if MethodKind = okInterface then
      for var Other in Methods do
      begin
        var OtherKind: TOutlineKind;
        if not SameText(Other.Name, Method.Name) or not KindOf(Other.TypeName, OtherKind) or (OtherKind <> okClass) then
          Continue;
        for var InterfaceName in InterfacesOf(Other.TypeName) do
          if SameText(InterfaceName, Method.TypeName) then
          begin
            Mark.ImplementedBy := Mark.ImplementedBy + [Other.TypeName + '.' + Other.Name];
            Mark.ImplementedPlaces := Mark.ImplementedPlaces + [Other.Place];
          end;
      end;
    Mark.TypeName := Method.TypeName;
    { the ancestor's that it overrides: the nearest one that declares it }
    if Method.IsOverride then
    begin
      var Current := BaseOf(Method.TypeName);
      for var Depth := 1 to 16 do
      begin
        if Current = '' then
          Break;
        var At := MethodOf(Current, Method.Name);
        if At >= 0 then
        begin
          Mark.Overrides := [Methods[At].TypeName + '.' + Methods[At].Name];
          Mark.OverridePlaces := [Methods[At].Place];
          Break;
        end;
        Current := BaseOf(Current);
      end;
    end;
    { the descendants' that override it }
    for var Other in Methods do
      if Other.IsOverride and SameText(Other.Name, Method.Name) and Descends(Other.TypeName, Method.TypeName) then
      begin
        Mark.Overridden := Mark.Overridden + [Other.TypeName + '.' + Other.Name];
        Mark.OverriddenPlaces := Mark.OverriddenPlaces + [Other.Place];
      end;
    if (Length(Mark.Overrides) = 0) and (Length(Mark.Overridden) = 0) and (Length(Mark.Implements) = 0) and
      (Length(Mark.ImplementedBy) = 0) then
      Continue;
    { at the declaration and at the implementation }
    Mark.Line0 := Method.Place.Line - 1;
    Result := Result + [Mark];
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, Method.TypeName + '.' + Method.Name) then
      begin
        Mark.Line0 := Outline.Root[Index].Line - 1;
        Result := Result + [Mark];
      end;
  end;
end;

procedure TIdeCodeInsight.RefreshOverrideMarks(AEditor: TCodeEditor; const AFileName: string);
begin
  if AEditor = nil then
    Exit;
  var Glyphs: TArray<TEditorLineGlyph> := nil;
  for var Mark in OverrideMarks(AEditor, AFileName) do
  begin
    var Glyph: TEditorLineGlyph;
    Glyph.Line := Mark.Line0;
    Glyph.Overrides := (Length(Mark.Overrides) > 0) or (Length(Mark.Implements) > 0);
    Glyph.Overridden := (Length(Mark.Overridden) > 0) or (Length(Mark.ImplementedBy) > 0);
    var Hints: TArray<string> := nil;
    if Length(Mark.Overrides) > 0 then
      Hints := Hints + [Format(SRes(@SOverridesMethod), [string.Join(', ', Mark.Overrides)])];
    if Length(Mark.Implements) > 0 then
      Hints := Hints + [Format(SRes(@SImplementsMethod), [string.Join(', ', Mark.Implements)])];
    if Length(Mark.Overridden) > 0 then
      Hints := Hints + [Format(SRes(@SOverriddenIn), [string.Join(', ', Mark.Overridden)])];
    if Length(Mark.ImplementedBy) > 0 then
      Hints := Hints + [Format(SRes(@SImplementedIn), [string.Join(', ', Mark.ImplementedBy)])];
    Glyph.Hint := string.Join(sLineBreak, Hints);
    Glyphs := Glyphs + [Glyph];
  end;
  AEditor.LineGlyphs := Glyphs;
  AEditor.OnLineGlyphClick := OverrideMarkClick;
end;

procedure TIdeCodeInsight.OverrideMarkClick(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint);
begin
  if not (ASender is TCodeEditor) or (Shell.Tabs.ActivePage = nil) then
    Exit;
  var Editor := TCodeEditor(ASender);
  var FileName := Shell.Tabs.ActivePage.Hint;
  for var Mark in OverrideMarks(Editor, FileName) do
  begin
    if Mark.Line0 <> ALine then
      Continue;
    var Popup := TPopupMenu.Create(Shell);
    var Titles := Mark.Overrides + Mark.Implements + Mark.Overridden + Mark.ImplementedBy;
    var Places := Mark.OverridePlaces + Mark.ImplementsPlaces + Mark.OverriddenPlaces + Mark.ImplementedPlaces;
    for var Index := 0 to High(Titles) do
      Popup.AddItem(Titles[Index], GoToPlaceHandler(Shell, Places[Index]));
    Popup.AddSeparator;
    var TypeName := Mark.TypeName;
    Popup.AddItem(SRes(@SCmdSearchTypeHierarchy), procedure(AItem: TObject)
      begin
        ShowTypeHierarchy(TypeName);
        Shell.ShowBottomPanel('hierarchy');
      end);
    Popup.Popup(AScreenPoint.X, AScreenPoint.Y);
    Exit;
  end;
end;

procedure TIdeCodeInsight.RefreshCodeLens(AEditor: TCodeEditor; const AFileName: string);
begin
  RefreshOverrideMarks(AEditor, AFileName);
  if AEditor = nil then
    Exit;
  AEditor.ClearD2DViewZones;
  if (AEditor = Shell.PeekHost) and (Length(Shell.PeekLines) > 0) then
    Shell.AddPeekZone(AEditor);
  if not EditorsCodeLens or not ',.pas,.fpr,.dpr,'.Contains(',' + LowerCase(ExtractFileExt(AFileName)) + ',') then
    Exit;
  var Sources := Shell.ProjectArea.ProjectSources;
  var Outline := Outlines.Outline(AFileName, AEditor.Text);
  for var Index := 0 to Outline.Root.Count - 1 do
  begin
    var Routine := Outline.Root[Index];
    if Routine.Kind <> okRoutine then
      Continue;
    var Name := LastNamePart(Routine.Name);
    var Line := Routine.Line - 1;
    var Column := Routine.Column;
    AEditor.AddD2DCodeLensAction(Line, Format(SRes(@SCodeLensReferences), [ReferenceCount(Sources, Name)]),
      CodeLensClick(Shell, AEditor, Line, Column));
  end;
end;

function TIdeCodeInsight.FileOutline(const AFileName: string): TOutline;
begin
  try
    var Time := TFile.GetLastWriteTime(AFileName);
    Result := Outlines.FileOutline(AFileName, Time);
    if Result = nil then
      Result := Outlines.KeepFile(AFileName, ReadSourceText(AFileName), Time);
  except
    { gone or held by another program: as if it were not there }
    Result := nil;
  end;
end;

function TIdeCodeInsight.KnownOutlines(AEditor: TCodeEditor): TArray<TOutline>;
begin
  Result := nil;
  var UsedNames: TArray<string> := nil;
  var Seen := TStringList.Create;
  try
    Seen.CaseSensitive := False;
    { the units this one uses (its own outline: the editor's text) }
    var Used := TStringList.Create;
    try
      Used.CaseSensitive := False;
      Used.Sorted := True;
      Used.Duplicates := dupIgnore;
      for var Index := 0 to Shell.Tabs.PageCount - 1 do
      begin
        var Page := Shell.Tabs.Pages[Index];
        if (Page.ControlCount > 0) and (Page.Controls[0] = AEditor) and (Page.Hint <> '') then
          for var UnitName in Outlines.Outline(Page.Hint, AEditor.Text).UsedUnits do
            Used.Add(UnitName);
      end;
      var ProjectFolder := '';
      if Shell.FFolder <> '' then
        ProjectFolder := IncludeTrailingPathDelimiter(ExpandFileName(Shell.FFolder));

      { the open texts first (what is typed, not what is saved) - only those in scope: this unit, the project's,
        the units it uses. Another project's open unit is not (before: Go to Declaration on TControl went to an
        open sample's Gui.Controls.pas, 2026-12-08) }
      for var Index := 0 to Shell.Tabs.PageCount - 1 do
      begin
        var Page := Shell.Tabs.Pages[Index];
        if (Page.ControlCount = 0) or not (Page.Controls[0] is TCodeEditor) or (Page.Hint = '') then
          Continue;
        if not (SameText(ExtractFileExt(Page.Hint), '.pas') or IsProgramFileName(Page.Hint)) then
          Continue;
        var Outline := Outlines.Outline(Page.Hint, TCodeEditor(Page.Controls[0]).Text);
        if Page.Controls[0] = AEditor then
          Result := [Outline] + Result
        else if ((ProjectFolder <> '') and ExpandFileName(Page.Hint).ToLower.StartsWith(ProjectFolder.ToLower)) or
          (Used.IndexOf(Outline.UnitName) >= 0) or (Used.IndexOf(ChangeFileExt(ExtractFileName(Page.Hint), '')) >= 0) then
          Result := Result + [Outline]
        else
          Continue;
        Seen.Add(Page.Hint);
      end;
      for var UnitName in Used do
        UsedNames := UsedNames + [UnitName];
    finally
      Used.Free;
    end;
    { the project's other units, from disk }
    if Shell.FFolder <> '' then
      for var FileName in Shell.ProjectArea.ProjectUnits do
        if Seen.IndexOf(FileName) < 0 then
        begin
          var Outline := FileOutline(FileName);
          if Assigned(Outline) then
            Result := Result + [Outline];
        end;
    { the units this one uses, open or not (the platform's own among them): the names the colours and tips know do
      not depend on which files happen to be open }
    for var UnitName in UsedNames do
    begin
      var UsedOutline := UnitOutline(UnitName);
      var Listed := not Assigned(UsedOutline);
      for var Outline in Result do
        Listed := Listed or (Outline = UsedOutline);
      if not Listed then
        Result := Result + [UsedOutline];
      { and those it hands on (uses export) }
      if Assigned(UsedOutline) then
        for var Handed in UsedOutline.ExportedUnits do
        begin
          var HandedOutline := UnitOutline(Handed);
          if Assigned(HandedOutline) and (TArray.IndexOf<TOutline>(Result, HandedOutline) < 0) then
            Result := Result + [HandedOutline];
        end;
    end;
  finally
    Seen.Free;
  end;
end;

function TIdeCodeInsight.UnitOutline(const AUnitName: string): TOutline;
begin
  Result := nil;
  if AUnitName = '' then
    Exit;

  if UnitFiles = nil then
  begin
    UnitFiles := TDictionary<string, string>.Create;
    UnitOutlines := TObjectDictionary<string, TOutline>.Create([doOwnsValues]);
    UnitOutlineTimes := TDictionary<string, Integer>.Create;

    var Folders: TArray<string> := [];
    var Lumi := LumiExePath;
    var Sources := ExpandFileName(ExtractFilePath(Lumi) + '..\source');
    if DirectoryExists(Sources) then
      Folders := Folders + [Sources];
    if (Shell.FFolder <> '') and DirectoryExists(Shell.FFolder) then
      Folders := Folders + [Shell.FFolder];
    { the project's last: its unit wins over a platform one of the same name }
    for var Folder in Folders do
      for var FileName in TDirectory.GetFiles(Folder, '*.pas', TSearchOption.soAllDirectories) do
        UnitFiles.AddOrSetValue(LowerCase(ChangeFileExt(ExtractFileName(FileName), '')), FileName);
  end;

  var FileName: string;
  if not UnitFiles.TryGetValue(LowerCase(AUnitName), FileName) then
    Exit;

  { open: what is typed }
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
  begin
    var Page := Shell.Tabs.Pages[Index];
    if SameText(Page.Hint, FileName) and (Page.ControlCount > 0) and (Page.Controls[0] is TCodeEditor) then
      Exit(Outlines.Outline(Page.Hint, TCodeEditor(Page.Controls[0]).Text));
  end;

  { else the file, read again only when it changed }
  var Key := LowerCase(FileName);
  var Age := FileAge(FileName);
  var Time: Integer;
  if UnitOutlineTimes.TryGetValue(Key, Time) and (Time = Age) and UnitOutlines.TryGetValue(Key, Result) then
    Exit;
  try
    Result := ParseOutline(ReadSourceText(FileName));
  except
    Exit(nil);
  end;
  UnitOutlines.AddOrSetValue(Key, Result);
  UnitOutlineTimes.AddOrSetValue(Key, Age);
end;

function TIdeCodeInsight.UnitLines(const AUnitName: string): TArray<string>;
begin
  Result := nil;
  { the table of unit files (made by the first UnitOutline) }
  if UnitFiles = nil then
    UnitOutline(AUnitName);
  var FileName: string;
  if (UnitFiles = nil) or not UnitFiles.TryGetValue(LowerCase(AUnitName), FileName) then
    Exit;

  var Open := Shell.EditorForFile(FileName);
  if Assigned(Open) then
    Exit(Open.Text.Replace(#13#10, #10).Split([#10]));

  if UnitLineCache = nil then
    UnitLineCache := TDictionary<string, TArray<string>>.Create;
  var Key := LowerCase(FileName) + '|' + IntToStr(FileAge(FileName));
  if UnitLineCache.TryGetValue(Key, Result) then
    Exit;
  try
    Result := TFile.ReadAllText(FileName, TEncoding.UTF8).Replace(#13#10, #10).Split([#10]);
  except
    Exit(nil);
  end;
  UnitLineCache.AddOrSetValue(Key, Result);
end;

function TIdeCodeInsight.DeclarationSummary(AOutline: TOutline; ANode: TOutlineNode): string;
const
  Longest = 70;
begin
  Result := '';
  if (AOutline = nil) or (ANode = nil) then
    Exit;
  var Lines := UnitLines(AOutline.UnitName);
  if (ANode.Line < 1) or (ANode.Line > Length(Lines)) then
    Exit;

  { an XML doc comment: its summary; else the comment as it is written }
  var First, Count: Integer;
  if FindXmlDocBlock(Lines, ANode.Line - 1, First, Count) then
    Result := ParseXmlDoc(Copy(Lines, First, Count)).Summary
  else
    Result := DeclarationComment(Lines, ANode.Line);

  { its first paragraph on one line, the markup's text only (<c>X</c>, <see cref="X"/> -> X) }
  Result := Result.Replace(#13#10, #10);
  var Gap := Pos(#10#10, Result);
  if Gap > 0 then
    Result := Copy(Result, 1, Gap - 1);
  Result := TRegEx.Replace(Result, '<see\s+cref="([^"]*)"\s*/>', '$1');
  Result := TRegEx.Replace(Result, '<[^>]*>', '');
  Result := Result.Replace('&lt;', '<').Replace('&gt;', '>').Replace('&amp;', '&');
  Result := Trim(TRegEx.Replace(Result, '\s+', ' '));
  if Length(Result) > Longest then
    Result := TrimRight(Copy(Result, 1, Longest - 3)) + '...';
end;

function TIdeCodeInsight.FindTypeDeep(const ATypeName: string; const AStart: TArray<TOutline>;
  out AIn: TOutline): TOutlineNode;
begin
  Result := nil;
  AIn := nil;
  var Queue := AStart;
  var Visited := TStringList.Create;
  try
    Visited.CaseSensitive := False;
    Visited.Sorted := True;
    for var Outline in AStart do
      if Outline.UnitName <> '' then
        Visited.Add(Outline.UnitName);

    { a bound on the units opened: a name found nowhere does not read the whole platform }
    var At := 0;
    while (At < Length(Queue)) and (Visited.Count < 150) do
    begin
      var Outline := Queue[At];
      Inc(At);
      Result := Outline.FindType(ATypeName);
      if Assigned(Result) then
      begin
        AIn := Outline;
        Exit;
      end;
      for var Used in Outline.UsedUnits do
        if Visited.IndexOf(Used) < 0 then
        begin
          Visited.Add(Used);
          var UsedOutline := UnitOutline(Used);
          if Assigned(UsedOutline) then
            Queue := Queue + [UsedOutline];
        end;
    end;
  finally
    Visited.Free;
  end;
end;

function TIdeCodeInsight.MemberCompletions(AEditor: TCodeEditor; const AQualifier: string; ALine: Integer): TArray<string>;
begin
  Result := nil;
  var TypeName := Shell.ChainTypeOf(AEditor, AQualifier, ALine);
  if TypeName = '' then
    Exit;
  var Known := KnownOutlines(AEditor);
  { Integer?: its own members after ".", those of its value after "?." }
  if TypeName.EndsWith('?') then
  begin
    TypeName := TypeName.TrimRight(['?']);
    if not AQualifier.EndsWith('?') then
      Exit(['HasValue|property: Boolean|True if it is not nil.',
        'Value|property: ' + TypeName + '|The value. Raises EInvalidOpException if it is nil.',
        'GetValueOrDefault|function(' + TypeName + '): ' + TypeName + '|The value, or the argument (without one: the zero value) if it is nil.']);
  end;
  var Seen := TStringList.Create;
  try
    Seen.CaseSensitive := False;
    { the type, then its ancestors (class(TBase, IFoo): the first), while they are found: in the known units, then
      the units they use (an ancestor: first the units of the unit it was found in) }
    var Steps := 0;
    while (TypeName <> '') and (Steps < 20) do
    begin
      Inc(Steps);
      var FoundIn: TOutline;
      var Found := FindTypeDeep(TypeName, Known, FoundIn);
      if Found = nil then
        Break;
      Known := [FoundIn] + Known;
      for var Index := 0 to Found.Count - 1 do
      begin
        var Member := Found[Index];
        if not (Member.Kind in [okField, okMethod, okProperty, okEnumValue, okConst]) or (Seen.IndexOf(Member.Name) >= 0) then
          Continue;
        Seen.Add(Member.Name);
        { as Delphi's list: what it is and its signature, then what its comment says }
        var Signature := '';
        case Member.Kind of
          okMethod:
            Signature := (if Member.Detail.Contains('):') or Member.Detail.StartsWith(':') then 'function' else 'procedure') +
              (if Member.Detail.StartsWith(':') then Member.Detail else if Member.Detail <> '' then ' ' + Member.Detail else '');
          okProperty:
            Signature := 'property: ' + Member.Detail;
          okField:
            Signature := 'var: ' + Member.Detail;
          okEnumValue:
            Signature := 'value';
        else
          Signature := 'const' + (if Member.Detail <> '' then ': ' + Member.Detail else '');
        end;
        { a long signature cut: the column takes the longest one's width, the description after it }
        if Length(Signature) > 48 then
          Signature := TrimRight(Copy(Signature, 1, 45)) + '...';
        Result := Result + [Member.Name + '|' + Signature + '|' + DeclarationSummary(FoundIn, Member)];
      end;
      { class(TBase, ...) }
      TypeName := '';
      var Open := Pos('(', Found.Detail);
      if Open > 0 then
        TypeName := Trim(Copy(Found.Detail, Open + 1, MaxInt).Split([',', ')'])[0])
      { another name of a type: Check = TCheck }
      else if (Found.Count = 0) and TRegEx.IsMatch(Found.Detail, '^\w+$') and not SameText(Found.Detail, Found.Name) then
        TypeName := Found.Detail;
    end;
  finally
    Seen.Free;
  end;
end;

function TIdeCodeInsight.FindDeclaration(AEditor: TCodeEditor; const AFileName: string; out ATargetFile: string;
  out ALine, AColumn: Integer): Boolean;
begin
  var Node: TOutlineNode;
  Result := DeclarationAt(AEditor, AEditor.TextPosition, ATargetFile, ALine, AColumn, Node);
end;

function TIdeCodeInsight.BodyLineOf(const AFileName: string; ANode: TOutlineNode): Integer;
begin
  Result := 0;
  var BodyName := ANode.Name;
  if (ANode.Kind = okMethod) and Assigned(ANode.Parent) then
    BodyName := ANode.Parent.Name + '.' + ANode.Name;

  var Outline := Outlines.Outline(AFileName, Shell.UnitText(AFileName));
  for var Index := 0 to Outline.Root.Count - 1 do
  begin
    var Body := Outline.Root[Index];
    if (Body.Kind = okRoutine) and SameText(Body.Name, BodyName) and (Body.Line <> ANode.Line) and (Body.EndLine > Body.Line) then
      Exit(Body.Line);
  end;
end;

type
  { what a declaration tip shows: the declaration as code, its comment - an XML doc read into its parts (HasDoc),
    else its text (a parameter's: its <param> text, XML) - and where it is }
  TTipParts = record
    Head: string;
    HasDoc: Boolean;
    Doc: TXmlDoc;
    Comment: string;
    CommentIsXml: Boolean;
    FileName: string;
    Line: Integer;
  end;

{ the comment over line ALine (from 1) of AFileName into AParts: its XML doc's parts when it is one, its text }
procedure ReadTipComment(AInsight: TIdeCodeInsight; const AFileName: string; ALine: Integer; var AParts: TTipParts);
begin
  AParts.Comment := AInsight.Shell.CommentAt(AFileName, ALine);
  var Lines := AInsight.Shell.UnitText(AFileName).Replace(#13#10, #10).Split([#10]);
  var First, Count: Integer;
  AParts.HasDoc := FindXmlDocBlock(Lines, ALine - 1, First, Count);
  if AParts.HasDoc then
    AParts.Doc := ParseXmlDoc(Copy(Lines, First, Count));
end;

{ the parts of the tip over a parameter or local }
function LocalTipParts(AInsight: TIdeCodeInsight; AEditor: TCodeEditor; const AFileName: string;
  const ALocal: TLocalDeclaration): TTipParts;
begin
  Result := Default(TTipParts);
  Result.FileName := AFileName;
  Result.Line := ALocal.Line;
  case ALocal.Kind of
    lkParameter, lkLambda:
      Result.Head := ALocal.Name;
    lkConst:
      Result.Head := 'const ' + ALocal.Name;
  else
    Result.Head := 'var ' + ALocal.Name;
  end;

  if ALocal.TypeText <> '' then
    Result.Head := Result.Head + ': ' + ALocal.TypeText;

  if ALocal.Kind = lkLambda then
    Exit;
  if ALocal.Kind <> lkParameter then
  begin
    Result.Comment := AInsight.Shell.CommentAt(AFileName, ALocal.Line);
    Exit;
  end;

  { a parameter: its text in the routine's XML doc - over its body, else over its declaration (the class's method,
    the interface's routine) }
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Outline := AInsight.Outlines.Outline(AFileName, AEditor.Text);
  var DocLines: TArray<Integer> := nil;
  for var Index := 0 to Outline.Root.Count - 1 do
  begin
    var Body := Outline.Root[Index];
    if (Body.Kind <> okRoutine) or (Body.Line > ALocal.Line) or (Body.EndLine < ALocal.Line) then
      Continue;

    DocLines := [Body.Line];
    var Dot := LastDelimiter('.', Body.Name);
    var Owner := if Dot > 0 then Outline.FindType(Copy(Body.Name, 1, Dot - 1)) else Outline.Root;
    var Declared := if Assigned(Owner) then Owner.Find(Copy(Body.Name, Dot + 1, MaxInt), okMethod) else nil;
    if (Declared = nil) and (Dot = 0) then
      Declared := Outline.Root.Find(Body.Name, okRoutine);
    if Assigned(Declared) and (Declared.Line <> Body.Line) then
      DocLines := DocLines + [Declared.Line];
  end;

  for var DocLine in DocLines do
  begin
    var First, Count: Integer;
    if (Result.Comment = '') and FindXmlDocBlock(Lines, DocLine - 1, First, Count) then
      Result.Comment := ParseXmlDoc(Copy(Lines, First, Count)).ParamText(ALocal.Name);
  end;

  Result.CommentIsXml := True;
end;

{ the parts of the tip over the name at APosition; False when it names nothing known }
function TipParts(AInsight: TIdeCodeInsight; AEditor: TCodeEditor; const APosition: TTextEditorTextPosition;
  out AParts: TTipParts): Boolean;
begin
  AParts := Default(TTipParts);
  var Target: string;
  var Line, Column: Integer;
  var Node: TOutlineNode;
  var Local: TLocalDeclaration;
  if not AInsight.DeclarationAt(AEditor, APosition, Target, Line, Column, Node, Local) then
    Exit(False);

  if Local.Name <> '' then
  begin
    AParts := LocalTipParts(AInsight, AEditor, Target, Local);
    Exit(True);
  end;

  if Node = nil then
    Exit(False);

  var Detail := Node.Detail;
  var Head := '';
  case Node.Kind of
    okClass, okRecord, okInterface, okEnum, okTypeAlias, okRoutineType:
      Head := 'type ' + Node.Name + ' = ' + (if Node.Kind = okEnum then '(...)' else Detail);
    okMethod, okRoutine:
      Head := (if Detail.Contains('):') or Detail.StartsWith(':') then 'function ' else 'procedure ') + Node.Name + Detail;
    okProperty:
      Head := 'property ' + Node.Name + ': ' + Detail;
    okField, okVar:
      Head := 'var ' + Node.Name + ': ' + Detail;
    okConst:
      Head := 'const ' + Node.Name + (if Detail <> '' then ': ' + Detail else '');
    okResourceString:
      Head := 'resourcestring ' + Node.Name;
    okEnumValue:
      Head := Node.Name + ' (' + (if Assigned(Node.Parent) then Node.Parent.Name else '') + ')';
  else
    Head := Node.Name;
  end;

  { a member: its type's name in front }
  if (Node.Kind in [okMethod, okProperty, okField]) and Assigned(Node.Parent) and (Node.Parent.Kind in [okClass, okRecord, okInterface]) then
    Head := Head.Replace(' ' + Node.Name, ' ' + Node.Parent.Name + '.' + Node.Name);

  AParts.Head := Head;
  AParts.FileName := Target;
  AParts.Line := Line;

  { its comment (Help Insight); a routine's without one: the comment over its body }
  ReadTipComment(AInsight, Target, Line, AParts);
  if (AParts.Comment = '') and (Node.Kind in [okMethod, okRoutine]) then
  begin
    var BodyLine := AInsight.BodyLineOf(Target, Node);
    if BodyLine > 0 then
      ReadTipComment(AInsight, Target, BodyLine, AParts);
  end;

  Result := True;
end;

{ XML text as plain text: <see cref="X"/> -> X, the other tags away, the entities as characters }
function PlainXmlDocText(const AXml: string): string;
begin
  Result := TRegEx.Replace(AXml, '<(?:see|paramref|typeparamref|seealso)\s+(?:cref|name)="([^"]*)"\s*/>', '$1');
  Result := TRegEx.Replace(Result, '<[^>]*>', '');
  Result := Trim(Result.Replace('&lt;', '<').Replace('&gt;', '>').Replace('&amp;', '&'));
end;

function TIdeCodeInsight.DeclarationTip(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
begin
  Result := '';
  var Parts: TTipParts;
  if not TipParts(Self, AEditor, APosition, Parts) then
    Exit;

  var Comment := if Parts.CommentIsXml then PlainXmlDocText(Parts.Comment) else Parts.Comment;
  if Parts.HasDoc then
  begin
    { the XML doc's parts as text: the summary, "Name: text" for each parameter, the result, the remarks }
    var Pieces: TArray<string> := nil;
    if Trim(Parts.Doc.Summary) <> '' then
      Pieces := Pieces + [PlainXmlDocText(Parts.Doc.Summary)];
    for var Param in Parts.Doc.Params do
      if Trim(Param.Text) <> '' then
        Pieces := Pieces + [Param.Name + ': ' + PlainXmlDocText(Param.Text)];
    if Trim(Parts.Doc.Returns) <> '' then
      Pieces := Pieces + [PlainXmlDocText(Parts.Doc.Returns)];
    if Trim(Parts.Doc.Remarks) <> '' then
      Pieces := Pieces + [PlainXmlDocText(Parts.Doc.Remarks)];
    Comment := string.Join(sLineBreak, Pieces);
  end;

  if Length(Comment) > 800 then
    Comment := Copy(Comment, 1, 800) + '...';
  Result := Parts.Head + sLineBreak + (if Comment <> '' then Comment + sLineBreak else '') + ExtractFileName(Parts.FileName) +
    ' (' + IntToStr(Parts.Line) + ')';
end;

{ ---- the tip as the hint window draws it (Vcl.HtmlText) ---- }

{ text for the hint's markup: & < > as entities }
function HintEscape(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;');
end;

{ a colour as the markup's #RRGGBB }
function HintColor(AColor: TColor): string;
begin
  var Rgb := ColorToRGB(AColor);
  Result := Format('#%.2x%.2x%.2x', [Rgb and $FF, (Rgb shr 8) and $FF, (Rgb shr 16) and $FF]);
end;

{ the words a declaration's head shows as the editor shows reserved words: the reserved ones and the directives a
  declaration has }
function IsHeadKeyword(const AWord: string): Boolean;
const
  Directives = '|read|write|default|stored|index|nodefault|implements|overload|override|virtual|dynamic|abstract|' +
    'reintroduce|static|stdcall|cdecl|register|external|forward|deprecated|platform|experimental|out|private|' +
    'protected|public|published|strict|helper|reference|operator|';
begin
  Result := IsReservedWord(AWord) or Directives.Contains('|' + LowerCase(AWord) + '|');
end;

function TIdeCodeInsight.CodeRuns(AEditor: TCodeEditor; const ACode: string): TArray<TCodeRun>;
begin
  Result := nil;
  var Colors := AEditor.Colors;
  var Runs: TArray<TCodeRun> := nil;
  var Add := procedure(AStart, AStop: Integer; AColor: System.UITypes.TColor; ABold: Boolean)
    begin
      if AStop <= AStart then
        Exit;
      var Run: TCodeRun;
      Run.Start := AStart;
      Run.Length := AStop - AStart;
      Run.Color := AColor;
      Run.Bold := ABold;
      Runs := Runs + [Run];
    end;
  { what is between the tokens: spaces, a comment }
  var AddBetween := procedure(AStart, AStop: Integer)
    begin
      Add(AStart, AStop, if Trim(Copy(ACode, AStart, AStop - AStart)) <> '' then Colors.EditorCommentForeground
        else Colors.EditorForeground, False);
    end;

  var At := 1;
  for var Token in Tokenize(ACode) do
  begin
    if Token.Kind = tkEnd then
      Break;

    var Start := Token.Offset + 1;
    AddBetween(At, Start);
    At := Start + Length(Token.Text);

    var Color := Colors.EditorForeground;
    var Bold := False;
    case Token.Kind of
      tkIdentifier:
        if IsHeadKeyword(Token.Text) then
        begin
          Color := Colors.EditorReservedWordForeground;
          Bold := True;
        end
        else
          case NameKind(AEditor, Token.Text) of
            't': Color := System.UITypes.TColor($807F00);
            'r': Color := System.UITypes.TColor($265E79);
            'f': Color := System.UITypes.TColor($801000);
          end;
      tkNumber:
        Color := Colors.EditorNumberForeground;
      tkString:
        Color := Colors.EditorStringForeground;
      tkSymbol:
        Color := Colors.EditorSymbolForeground;
      tkDirective:
        Color := Colors.EditorDirectiveForeground;
    end;
    Add(Start, At, Color, Bold);
  end;
  AddBetween(At, Length(ACode) + 1);
  Result := Runs;
end;

function TIdeCodeInsight.HighlightedCode(AEditor: TCodeEditor; const ACode: string): string;
begin
  Result := '';
  for var Run in CodeRuns(AEditor, ACode) do
  begin
    var Text := Copy(ACode, Run.Start, Run.Length);
    if Trim(Text) = '' then
    begin
      Result := Result + HintEscape(Text);
      Continue;
    end;
    var Piece := '<span style="color:' + HintColor(Run.Color) + '">' + HintEscape(Text) + '</span>';
    Result := Result + (if Run.Bold then '<b>' + Piece + '</b>' else Piece);
  end;
  Result := '<code>' + Result + '</code>';
end;

{ ---- TCodeRows ---- }

constructor TCodeRows.Create(AOwner: TComponent; AShell: Vcl.WinForms.TWinForm; AEditor: TCodeEditor; AKind: TCodeRowKind);
begin
  inherited Create(AOwner);
  FShell := AShell;
  FEditor := AEditor;
  FKind := AKind;
  FRuns := TDictionary<string, TArray<TCodeRun>>.Create;
end;

destructor TCodeRows.Destroy;
begin
  FRuns.Free;
  inherited Destroy;
end;

procedure TCodeRows.Attach(AList: TListBox);
begin
  AList.OnDrawItemText := ItemText;
end;

procedure TCodeRows.Attach(ATree: TTreeView);
begin
  ATree.OnDrawNodeText := NodeText;
end;

procedure TCodeRows.ItemText(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect;
  ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  var List := TListBox(ASender);
  DrawRow(ACanvas, ARect, List.Items[AIndex].Caption, List.Font.Name, List.Font.Size);
  AHandled := True;
end;

procedure TCodeRows.NodeText(ANode: TTreeNode; ACanvas: TD2DCanvas; const ARect: TRect; var ADone: Boolean);
begin
  DrawRow(ACanvas, ARect, ANode.Text, SLang('system.font'), 9);
  ADone := True;
end;

procedure TCodeRows.DrawRow(ACanvas: TD2DCanvas; const ARect: TRect; const AText, AFontName: string; AFontSize: Integer);
begin
  { what comes before the code }
  { among the changes of several files, a file's name }
  var IsHeading := (FKind = crChange) and (Copy(AText, 7, 2) <> '- ') and (Copy(AText, 7, 2) <> '+ ');
  var Before := case FKind of
    crChange: if IsHeading then 0 else 8;
    crPlace: Max(Pos('): ', AText) + 2, 0);
    else 0;
  var Code := Copy(AText, Before + 1, MaxInt);
  var Runs: TArray<TCodeRun>;
  if not FRuns.TryGetValue(Code, Runs) then
  begin
    Runs := TIdeShell(FShell).CodeInsight.CodeRuns(FEditor, Code);
    FRuns.Add(Code, Runs);
  end;

  { a line that goes, one that comes }
  if (FKind = crChange) and not IsHeading then
    ACanvas.FillRect(ARect, Theme(if Copy(AText, 7, 1) = '-' then 'status.danger' else 'status.success'), 0.12);
  ACanvas.PushClip(ARect);
  try
    var CodeFont := if TIdeShell(FShell).Options.EditorFont <> '' then TIdeShell(FShell).Options.EditorFont else 'Consolas';
    var Left := ARect.Left;
    if FKind = crPlace then
    begin
      ACanvas.DrawTextRect(Rect(Left, ARect.Top, ARect.Right, ARect.Bottom), Copy(AText, 1, Before), taLeftJustify,
        Theme('text.secondary'), 1.0, 0, False);
      Inc(Left, ACanvas.TextWidth(Copy(AText, 1, Before)));
    end;
    ACanvas.SetFont(CodeFont, AFontSize);
    if FKind = crChange then
    begin
      ACanvas.DrawTextRect(Rect(Left, ARect.Top, ARect.Right, ARect.Bottom), Copy(AText, 1, Before), taLeftJustify,
        Theme('text.secondary'), 1.0, 0, False);
      Inc(Left, Round(ACanvas.TextPrefixWidth(AText, Before)));
    end;
    for var Run in Runs do
    begin
      ACanvas.SetFont(CodeFont, AFontSize);
      var X := Left + Round(ACanvas.TextPrefixWidth(Code, Run.Start - 1));
      if Run.Bold then
        ACanvas.SetFont(CodeFont, AFontSize, True);
      ACanvas.DrawTextRect(Rect(X, ARect.Top, Max(X, ARect.Right), ARect.Bottom), Copy(Code, Run.Start, Run.Length), taLeftJustify,
        Run.Color, 1.0, 0, False);
    end;
  finally
    ACanvas.PopClip;
    ACanvas.SetFont(AFontName, AFontSize);
  end;
end;

function TIdeCodeInsight.XmlDocMarkup(AEditor: TCodeEditor; const AXml: string): string;
begin
  { the tags' text: <c>X</c> as code, <see cref="X"/> and <paramref name="X"/> as a name in code, a paragraph (a
    blank line, <para>) on a line of its own, the other tags' text only; the lines of a paragraph run on }
  Result := '';
  var Text := AXml.Replace(#13#10, #10);
  var At := 1;
  var InCode := False;
  var CodeText := '';
  for var TagFound in TRegEx.Matches(Text, '<(/?)([A-Za-z]+)([^>]*)>') do
  begin
    var Between := Copy(Text, At, TagFound.Index - At);
    if InCode then
      CodeText := CodeText + Between
    else
      Result := Result + HintEscape(Between);
    At := TagFound.Index + TagFound.Length;

    var Closing := TagFound.Groups[1].Value = '/';
    var Tag := LowerCase(TagFound.Groups[2].Value);
    var Attributes := TagFound.Groups[3].Value;
    if Tag = 'c' then
    begin
      if Closing then
      begin
        Result := Result + HighlightedCode(AEditor, CodeText.Replace('&lt;', '<').Replace('&gt;', '>').Replace('&amp;', '&'));
        CodeText := '';
      end;

      InCode := not Closing;
    end
    else if (Tag = 'see') or (Tag = 'paramref') or (Tag = 'typeparamref') or (Tag = 'seealso') then
    begin
      var Named := TRegEx.Match(Attributes, '(?:cref|name)\s*=\s*"([^"]*)"');
      if Named.Success then
        Result := Result + HighlightedCode(AEditor, Named.Groups[1].Value);
    end
    else if (Tag = 'para') and not Closing and (Result <> '') then
      Result := Result + '<br>';
  end;

  Result := Result + HintEscape(Copy(Text, At, MaxInt));
  Result := Trim(Result.Replace(#10#10, '<br>').Replace(#10, ' '));
  while Result.Contains('  ') do
    Result := Result.Replace('  ', ' ');
  Result := Result.Replace('<br> ', '<br>');
end;

function TIdeCodeInsight.DeclarationTipHtml(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): string;
begin
  Result := '';
  var Parts: TTipParts;
  if not TipParts(Self, AEditor, APosition, Parts) then
    Exit;

  Result := '<html>' + HighlightedCode(AEditor, Parts.Head);
  var Body := '';
  if Parts.HasDoc then
  begin
    var Doc := Parts.Doc;
    if Trim(Doc.Summary) <> '' then
      Body := XmlDocMarkup(AEditor, Doc.Summary);

    var Described: TArray<TXmlDocParam> := nil;
    for var Param in Doc.Params do
      if Trim(Param.Text) <> '' then
        Described := Described + [Param];
    if Length(Described) > 0 then
    begin
      Body := Body + (if Body <> '' then '<br>' else '') + '<b>' + HintEscape(SRes(@SXmlDocParameters)) + '</b>';
      for var Param in Described do
        Body := Body + '<br>' + HighlightedCode(AEditor, Param.Name) + ' - ' + XmlDocMarkup(AEditor, Param.Text);
    end;

    if Trim(Doc.Returns) <> '' then
      Body := Body + (if Body <> '' then '<br>' else '') + '<b>' + HintEscape(SRes(@SXmlDocReturns)) + '</b> ' +
        XmlDocMarkup(AEditor, Doc.Returns);
    if Trim(Doc.Remarks) <> '' then
      Body := Body + (if Body <> '' then '<br>' else '') + '<b>' + HintEscape(SRes(@SXmlDocRemarks)) + '</b><br>' +
        XmlDocMarkup(AEditor, Doc.Remarks);
  end
  else if Parts.CommentIsXml then
    Body := XmlDocMarkup(AEditor, Parts.Comment)
  else if Parts.Comment <> '' then
  begin
    var Comment := Parts.Comment;
    if Length(Comment) > 800 then
      Comment := Copy(Comment, 1, 800) + '...';
    Body := HintEscape(Comment).Replace(#13#10, '<br>').Replace(#10, '<br>');
  end;

  if Body <> '' then
    Result := Result + '<hr dotted>' + Body;
  Result := Result + '<hr dotted><span style="color:' + HintColor(AEditor.Colors.EditorCommentForeground) + '">' +
    HintEscape(ExtractFileName(Parts.FileName) + ' (' + IntToStr(Parts.Line) + ')') + '</span>';
end;

function TIdeCodeInsight.DeclarationAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out ATargetFile: string;
  out ALine, AColumn: Integer; out ANode: TOutlineNode): Boolean;
begin
  var Local: TLocalDeclaration;
  Result := DeclarationAt(AEditor, APosition, ATargetFile, ALine, AColumn, ANode, Local);
end;

function TIdeCodeInsight.DeclarationAt(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; out ATargetFile: string;
  out ALine, AColumn: Integer; out ANode: TOutlineNode; out ALocal: TLocalDeclaration): Boolean;

  function FileOf(AOutline: TOutline): string;
  begin
    Result := '';
    for var Index := 0 to Shell.Tabs.PageCount - 1 do
      if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) and
        (Outlines.Outline(Shell.Tabs.Pages[Index].Hint, TCodeEditor(Shell.Tabs.Pages[Index].Controls[0]).Text) = AOutline) then
        Exit(Shell.Tabs.Pages[Index].Hint);
    if Shell.FFolder <> '' then
      for var FileName in Shell.ProjectArea.ProjectUnits do
        if Outlines.Contains(FileName) and (Shell.EditorForFile(FileName) = nil) and (FileOutline(FileName) = AOutline) then
          Exit(FileName);
    var SourceFile: string;
    var SourceOutline: TOutline;
    if Assigned(UnitFiles) and UnitFiles.TryGetValue(LowerCase(AOutline.UnitName), SourceFile) and
      UnitOutlines.TryGetValue(LowerCase(SourceFile), SourceOutline) and (SourceOutline = AOutline) then
      Exit(SourceFile);
  end;

  function Found(AOutline: TOutline; AFound: TOutlineNode; out ATarget: string; out ALineOut, AColumnOut: Integer): Boolean;
  begin
    ATarget := FileOf(AOutline);
    ALineOut := AFound.Line;
    AColumnOut := AFound.Column;
    ANode := AFound;
    Result := ATarget <> '';
  end;

begin
  Result := False;
  ATargetFile := '';
  ALine := 0;
  AColumn := 0;
  ANode := nil;
  ALocal := Default(TLocalDeclaration);
  var Caret := APosition;
  if Caret.Line >= AEditor.Lines.Count then
    Exit;
  var LineText := AEditor.Lines[Caret.Line];
  { the name the caret is in (columns from 1), and a qualifier before a dot }
  var WordStart := Min(Caret.Char, Length(LineText) + 1);
  while (WordStart > 1) and CharInSet(LineText[WordStart - 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Dec(WordStart);
  var WordStop := WordStart;
  while (WordStop <= Length(LineText)) and CharInSet(LineText[WordStop], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Inc(WordStop);
  var Name := Copy(LineText, WordStart, WordStop - WordStart);
  if Name = '' then
    Exit;
  var Qualifier := '';
  if (WordStart > 2) and (LineText[WordStart - 1] = '.') then
    Qualifier := ChainBefore(LineText, WordStart - 1);
  { a member set or tested in brackets: "X with (Name := 1)" }
  var OfBracket := Shell.MemberQualifierAt(AEditor, Caret.Line + 1, WordStart);
  if OfBracket <> '' then
    Qualifier := OfBracket;
  var Known := KnownOutlines(AEditor);
  { X.Member: in X's type, then its ancestors }
  if Qualifier <> '' then
  begin
    var TypeName := Shell.ChainTypeOf(AEditor, Qualifier, Caret.Line + 1).TrimRight(['?']);
    var Search := Known;
    var Steps := 0;
    while (TypeName <> '') and (Steps < 20) do
    begin
      Inc(Steps);
      var OwnerOutline: TOutline;
      var Owner := FindTypeDeep(TypeName, Search, OwnerOutline);
      if Owner = nil then
        Break;
      for var Index := 0 to Owner.Count - 1 do
        if SameText(Owner[Index].Name, Name) then
          Exit(Found(OwnerOutline, Owner[Index], ATargetFile, ALine, AColumn));
      Search := [OwnerOutline] + Known;
      TypeName := '';
      var Open := Pos('(', Owner.Detail);
      if Open > 0 then
        TypeName := Trim(Copy(Owner.Detail, Open + 1, MaxInt).Split([',', ')'])[0]);
    end;
  end;
  { unqualified: as scope finds it - the members of the type being declared (the caret in a class), of the
    method's class and its ancestors (the caret in TX.Method's body), then this unit's names, then the others' }
  if Length(Known) = 0 then
    Exit;
  var Own := Known[0];
  var CaretLine := Caret.Line + 1;

  { a parameter or local of the routine around the caret: the innermost that holds there }
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var Tokens := Tokenize(string.Join(#10, Lines));
  var Scopes := NameScopes(Tokens, Own);
  var Scope := if Qualifier = '' then ScopeAt(Scopes, Tokens, TokenIndexAt(Tokens, CaretLine, WordStart)) else -1;
  if Scope >= 0 then
  begin
    var Declared := Tokens[Scopes[Scope].NameAt];
    ALocal.Name := Declared.Text;
    ALocal.Line := Declared.Line;
    ALocal.Column := Declared.Column;
    ALocal.Kind := if Scopes[Scope].IsParameter then lkParameter else lkInlineVar;
    ALocal.TypeText := Scopes[Scope].TypeText;
    for var Index := 0 to Own.Root.Count - 1 do
    begin
      var Body := Own.Root[Index];
      if (Body.Kind <> okRoutine) or (Body.Line > CaretLine) or (Body.EndLine < CaretLine) then
        Continue;

      for var Local in RoutineLocals(Lines, Body.Line, Body.EndLine) do
        if (Local.Line = Declared.Line) and (Local.Column = Declared.Column) then
          ALocal := Local;
    end;
    if ALocal.Kind = lkLambda then
      ALocal.TypeText := Shell.TypeNameOf(AEditor, ALocal.Name, CaretLine);

    ATargetFile := FileOf(Own);
    ALine := ALocal.Line;
    AColumn := ALocal.Column;
    Exit(ATargetFile <> '');
  end;

  var ScopeType := '';
  for var TypeNode in Own.Types do
    if (TypeNode.Kind in [okClass, okRecord, okInterface]) and (TypeNode.Line <= CaretLine) and (TypeNode.EndLine >= CaretLine) then
      ScopeType := TypeNode.Name;
  if ScopeType = '' then
    for var Index := 0 to Own.Root.Count - 1 do
    begin
      var Body := Own.Root[Index];
      if (Body.Kind = okRoutine) and (Body.Line <= CaretLine) and (Body.EndLine >= CaretLine) and (Pos('.', Body.Name) > 0) then
        ScopeType := Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1);
    end;
  if ScopeType <> '' then
  begin
    var Context: TCodeContext;
    Context.Lines := nil;
    Context.Known := Known;
    var Member := Shell.MemberOfIn(Context, ScopeType, Name);
    if Assigned(Member) then
      for var Outline in Known do
        if Outline.FindType(Member.Parent.Name) = Member.Parent then
          Exit(Found(Outline, Member, ATargetFile, ALine, AColumn));
  end;
  { a type, a unit routine (its declaration: the interface's, else the body), a variable or constant, an enum
    value - this unit's first }
  for var Outline in Known do
  begin
    var TypeNode := Outline.FindType(Name);
    if Assigned(TypeNode) then
      Exit(Found(Outline, TypeNode, ATargetFile, ALine, AColumn));
  end;
  for var Outline in Known do
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[Index];
      if (Node.Kind in [okRoutine, okVar, okConst, okResourceString]) and SameText(Node.Name, Name) then
        Exit(Found(Outline, Node, ATargetFile, ALine, AColumn));
    end;
  for var Outline in Known do
    for var TypeNode in Outline.Types do
      for var Index := 0 to TypeNode.Count - 1 do
        if (TypeNode[Index].Kind = okEnumValue) and SameText(TypeNode[Index].Name, Name) then
          Exit(Found(Outline, TypeNode[Index], ATargetFile, ALine, AColumn));
end;

function TIdeCodeInsight.OpenDeclarationAt(AEditor: TCodeEditor;
  const APosition: TTextEditorTextPosition): Boolean;
begin
  var Target: string;
  var Line, Column: Integer;
  var Node: TOutlineNode;
  Result := DeclarationAt(AEditor, APosition, Target, Line, Column, Node);
  if not Result then
    Exit;
  Shell.RecordPlace;
  var TargetEditor := Shell.OpenFile(Target);
  Result := Assigned(TargetEditor);
  if Result then
  begin
    TargetEditor.TextPosition := GetPosition(Column, Line - 1);
    TargetEditor.SetFocus;
  end;
end;

procedure TIdeCodeInsight.GoToDeclaration;
begin
  var Editor := Shell.ActiveEditor;
  if Assigned(Editor) and not OpenDeclarationAt(Editor, Editor.TextPosition) then
    Shell.Log(SRes(@SDeclarationNotFound));
end;

function TIdeCodeInsight.ParameterHint(AEditor: TCodeEditor; out ASignature, AMarked: string; out AArgument: Integer): Boolean;
begin
  Result := False;
  ASignature := '';
  AMarked := '';
  AArgument := 0;
  var Caret := AEditor.TextPosition;
  if Caret.Line >= AEditor.Lines.Count then
    Exit;
  { back from the caret over this line and up to 20 before: the ( no ) closes, the commas at its depth }
  var Depth := 0;
  var Commas := 0;
  var OpenLine := -1;
  var OpenAt := 0;
  for var LineIndex := Caret.Line downto Max(0, Caret.Line - 20) do
  begin
    var Text := AEditor.Lines[LineIndex];
    var Stop := if LineIndex = Caret.Line then Min(Caret.Char - 1, Length(Text)) else Length(Text);
    { the line's strings blanked: their parentheses and commas are not code }
    var Code := Text;
    var InString := False;
    for var Index := 1 to Length(Code) do
    begin
      if Code[Index] = '''' then
        InString := not InString
      else if InString then
        Code[Index] := ' ';
    end;
    var Comment := Pos('//', Code);
    if (Comment > 0) and (Comment <= Stop) then
      Stop := Comment - 1;
    for var Index := Stop downto 1 do
    begin
      case Code[Index] of
        ')', ']': Inc(Depth);
        '[': Dec(Depth);
        '(':
          if Depth = 0 then
          begin
            OpenLine := LineIndex;
            OpenAt := Index;
            Break;
          end
          else
            Dec(Depth);
        ',': if Depth = 0 then Inc(Commas);
        ';': if Depth = 0 then Exit;
      end;
    end;
    if OpenLine >= 0 then
      Break;
  end;
  if OpenLine < 0 then
    Exit;
  { the name before the (, and its qualifier: X.Name( / Name( }
  var Text := AEditor.Lines[OpenLine];
  var NameEnd := OpenAt - 1;
  while (NameEnd > 0) and (Text[NameEnd] = ' ') do
    Dec(NameEnd);
  var NameStart := NameEnd;
  while (NameStart > 0) and CharInSet(Text[NameStart], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Dec(NameStart);
  var Name := Copy(Text, NameStart + 1, NameEnd - NameStart);
  if Name = '' then
    Exit;
  var Qualifier := '';
  if (NameStart > 1) and (Text[NameStart] = '.') then
    Qualifier := ChainBefore(Text, NameStart);
  { a method called in brackets: "X with (SetBounds(" }
  var OfBracket := Shell.MemberQualifierAt(AEditor, OpenLine + 1, NameStart + 1);
  if OfBracket <> '' then
    Qualifier := OfBracket;
  var Known := KnownOutlines(AEditor);
  var Detail := '';
  if Qualifier <> '' then
  begin
    var TypeName := Shell.ChainTypeOf(AEditor, Qualifier, Caret.Line + 1).TrimRight(['?']);
    var Steps := 0;
    while (Detail = '') and (TypeName <> '') and (Steps < 20) do
    begin
      Inc(Steps);
      var Owner: TOutlineNode := nil;
      for var Outline in Known do
        if Owner = nil then
          Owner := Outline.FindType(TypeName);
      if Owner = nil then
        Break;
      for var Index := 0 to Owner.Count - 1 do
        if (Owner[Index].Kind = okMethod) and SameText(Owner[Index].Name, Name) then
        begin
          Detail := Owner[Index].Detail;
          Break;
        end;
      TypeName := '';
      var Open := Pos('(', Owner.Detail);
      if Open > 0 then
        TypeName := Trim(Copy(Owner.Detail, Open + 1, MaxInt).Split([',', ')'])[0]);
    end;
  end
  else
  begin
    for var Outline in Known do
      for var Index := 0 to Outline.Root.Count - 1 do
        if (Detail = '') and (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, Name) then
          Detail := Outline.Root[Index].Detail;
    { a method of this unit's class, called from its own methods }
    if (Detail = '') and (Length(Known) > 0) then
      for var TypeNode in Known[0].Types do
        for var Index := 0 to TypeNode.Count - 1 do
          if (Detail = '') and (TypeNode[Index].Kind = okMethod) and SameText(TypeNode[Index].Name, Name) then
            Detail := TypeNode[Index].Detail;
  end;
  if (Detail = '') or not Detail.StartsWith('(') then
    Exit;
  { (A: T; const B, C: U): R - the parameters are the names; the caret's argument is the Commas-th of them }
  var Close := Detail.LastIndexOf(')');
  var Inside := Copy(Detail, 2, Close - 1);
  var Groups := Inside.Split([';']);
  var Marked := '';
  var Argument := 0;
  for var GroupIndex := 0 to High(Groups) do
  begin
    var Group := Trim(Groups[GroupIndex]);
    var Colon := Pos(':', Group);
    var Names := if Colon > 0 then Copy(Group, 1, Colon - 1) else Group;
    var NameCount := Length(Names.Split([','], TStringSplitOptions.ExcludeEmpty));
    var Part := Group;
    if (Commas >= Argument) and (Commas < Argument + Max(1, NameCount)) then
      Part := '**' + Group + '**';
    Inc(Argument, Max(1, NameCount));
    Marked := Marked + (if GroupIndex > 0 then '; ' else '') + Part;
  end;
  ASignature := Name + Detail;
  AMarked := Name + '(' + Marked + Copy(Detail, Close + 1, MaxInt);
  AArgument := Commas;
  Result := True;
end;

procedure TIdeCodeInsight.ShowParameterHint(AEditor: TCodeEditor);
begin
  var Signature, Marked: string;
  var Argument: Integer;
  if not ParameterHint(AEditor, Signature, Marked, Argument) then
  begin
    HideParameterHint;
    Exit;
  end;
  if ParameterHintWindow = nil then
    ParameterHintWindow := THintWindow.Create(Shell);
  { over the caret's line (the completion list opens under it) }
  var Html := '<html><code>' + Marked.Replace('<', '&lt;').Replace('>', '&gt;').Replace('**', #1) + '</code>';
  var Bold := True;
  while Pos(#1, Html) > 0 do
  begin
    var At := Pos(#1, Html);
    Html := Copy(Html, 1, At - 1) + (if Bold then '<b>' else '</b>') + Copy(Html, At + 1, MaxInt);
    Bold := not Bold;
  end;
  var Point := AEditor.ClientToScreen(AEditor.ViewPositionToPixels(AEditor.ViewPosition));
  var Rect := ParameterHintWindow.CalcHintRect(640, Html, nil);
  OffsetRect(Rect, Point.X, Point.Y - Rect.Height - 4);
  ParameterHintWindow.ActivateHint(Rect, Html);
end;

procedure TIdeCodeInsight.HideParameterHint;
begin
  if Assigned(ParameterHintWindow) and ParameterHintWindow.HandleAllocated then
    ParameterHintWindow.ReleaseHandle;
end;

function TIdeCodeInsight.UnitsDeclaring(AEditor: TCodeEditor; const AName: string): TArray<string>;

  procedure Add(const AUnit: string);
  begin
    for var Known in Result do
      if SameText(Known, AUnit) then
        Exit;
    Result := Result + [AUnit];
  end;

begin
  Result := nil;
  if AName = '' then
    Exit;
  { the project's units (not the editor's own) }
  var Known := KnownOutlines(AEditor);
  for var Index := 1 to High(Known) do
  begin
    var Outline := Known[Index];
    if (Outline.UnitKind <> 'unit') or (Outline.UnitName = '') then
      Continue;
    var Declares := Assigned(Outline.FindType(AName));
    for var Node := 0 to Outline.Root.Count - 1 do
      if not Declares and (Outline.Root[Node].Kind in [okRoutine, okVar, okConst, okResourceString]) and
        not Outline.Root[Node].InImplementation and SameText(Outline.Root[Node].Name, AName) then
        Declares := True;
    if Declares then
      Add(Outline.UnitName);
  end;
  { the platform library's }
  if LibrarySymbols = nil then
  begin
    LibrarySymbols := TStringList.Create;
    var Lumi := LumiExePath;
    var SymbolsFile := ExpandFileName(ExtractFilePath(Lumi) + '..\lib\win64\symbols.txt');
    if FileExists(SymbolsFile) then
      LibrarySymbols.LoadFromFile(SymbolsFile, TEncoding.UTF8);
    LibrarySymbols.Sorted := True;
  end;
  var Key := UpperCase(AName) + #9;
  var At: Integer;
  LibrarySymbols.Find(Key, At);
  var Library_: TArray<string> := nil;
  while (At < LibrarySymbols.Count) and LibrarySymbols[At].StartsWith(Key) do
  begin
    Library_ := Library_ + [Copy(LibrarySymbols[At], Length(Key) + 1, MaxInt)];
    Inc(At);
  end;
  { the one most likely meant first }
  for var Rank := 0 to 3 do
    for var Each in Library_ do
      if UnitRank(Each) = Rank then
        Add(Each);
end;

function TIdeCodeInsight.UnusedUnits(AEditor: TCodeEditor): TArray<string>;
begin
  Result := nil;
  if AEditor = nil then
    Exit;
  UnitsDeclaring(AEditor, 'Load');   { the library's symbols loaded }
  var Outline := ParseOutline(AEditor.Text);
  try
    var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
    { the uses clauses' lines: not part of what the text uses }
    var InClause: TArray<Boolean>;
    SetLength(InClause, Length(Lines));
    var Listed: TArray<string> := nil;
    for var Index := 0 to Outline.Root.Count - 1 do
      if Outline.Root[Index].Kind = okUses then
      begin
        var Clause := Outline.Root[Index];
        var Last := Clause.Line - 1;
        if Clause.Count > 0 then
          Last := Clause[Clause.Count - 1].Line - 1;
        while (Last < High(Lines)) and not Lines[Last].Contains(';') do
          Inc(Last);
        for var LineIndex := Clause.Line - 1 to Min(Last, High(Lines)) do
          InClause[LineIndex] := True;
        for var Child := 0 to Clause.Count - 1 do
          Listed := Listed + [Clause[Child].Name];
      end;
    { the words the rest has (outside strings and comments) }
    var Words := TStringList.Create;
    try
      Words.Sorted := True;
      Words.Duplicates := dupIgnore;
      Words.CaseSensitive := False;
      var InBrace := False;
      var InParen := False;
      for var LineIndex := 0 to High(Lines) do
      begin
        if InClause[LineIndex] then
          Continue;
        var Code := Lines[LineIndex];
        var At := 1;
        while At <= Length(Code) do
        begin
          if InBrace then
          begin
            if Code[At] = '}' then InBrace := False;
            Inc(At);
          end
          else if InParen then
          begin
            if Copy(Code, At, 2) = '*)' then begin InParen := False; Inc(At); end;
            Inc(At);
          end
          else if (Code[At] = '{') and not IsBodyBrace(Code, At) then
          begin
            InBrace := True;
            Inc(At);
          end
          else if Copy(Code, At, 2) = '(*' then
          begin
            InParen := True;
            Inc(At, 2);
          end
          else if Copy(Code, At, 2) = '//' then
            Break
          else if Code[At] = '''' then
          begin
            var Close := Pos('''', Code, At + 1);
            At := if Close = 0 then Length(Code) + 1 else Close + 1;
          end
          else if CharInSet(Code[At], ['A'..'Z', 'a'..'z', '_']) then
          begin
            var Start := At;
            while (At <= Length(Code)) and CharInSet(Code[At], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
              Inc(At);
            Words.Add(Copy(Code, Start, At - Start));
          end
          else
            Inc(At);
        end;
      end;
      { what each known unit declares that the text has }
      var Known := KnownOutlines(AEditor);
      for var UnitName in Listed do
      begin
        var KnowsIt := False;
        var Used := Words.IndexOf(UnitName) >= 0;
        { a project unit }
        for var Index := 1 to High(Known) do
          if SameText(Known[Index].UnitName, UnitName) then
          begin
            KnowsIt := True;
            { the names it hands on are another unit's }
            Used := Used or (Known[Index].ExportedUnits <> nil);
            for var Node := 0 to Known[Index].Root.Count - 1 do
            begin
              var Declared := Known[Index].Root[Node];
              if Used or Declared.InImplementation or
                not (Declared.Kind in [okRoutine, okVar, okConst, okResourceString, okClass, okRecord, okInterface, okEnum, okTypeAlias, okRoutineType]) then
                Continue;
              { a generic one without its <T>; a helper's members are named, not the helper }
              var Head := LowerCase(Declared.Detail);
              Used := (Words.IndexOf(Declared.Name.Split(['<'])[0]) >= 0) or
                ((Declared.Kind in [okClass, okRecord]) and (Head.StartsWith('class helper') or Head.StartsWith('record helper')));
              if Declared.Kind = okEnum then
                for var Value := 0 to Declared.Count - 1 do
                  Used := Used or (Words.IndexOf(Declared[Value].Name) >= 0);
            end;
          end;
        { a library unit: NAME<tab>Unit lines }
        if not KnowsIt and Assigned(LibrarySymbols) then
          for var Line in LibrarySymbols do
            if Line.EndsWith(#9 + UnitName, True) then
            begin
              KnowsIt := True;
              if not Used and (Words.IndexOf(Copy(Line, 1, Pos(#9, Line) - 1)) >= 0) then
              begin
                Used := True;
                Break;
              end;
            end;
        if KnowsIt and not Used then
          Result := Result + [UnitName];
      end;
    finally
      Words.Free;
    end;
  finally
    Outline.Free;
  end;
end;

function TIdeCodeInsight.CompletionUsesUnit(AEditor: TCodeEditor; const AKeyword: string): string;
begin
  Result := '';
  { a member (X.Name) needs no unit }
  var Caret := AEditor.TextPosition;
  var LineText := if Caret.Line < AEditor.Lines.Count then AEditor.Lines[Caret.Line] else '';
  var Start := Min(Caret.Char, Length(LineText) + 1) - Length(AKeyword);
  if (Start > 1) and (LineText[Start - 1] = '.') then
    Exit;
  { this unit's own names }
  var Own := Outlines.Outline('', AEditor.Text);
  if Assigned(Own.FindType(AKeyword)) then
    Exit;
  for var Index := 0 to Own.Root.Count - 1 do
    if SameText(Own.Root[Index].Name, AKeyword) then
      Exit;
  for var TypeNode in Own.Types do
    if TypeNode.Kind = okEnum then
      for var Index := 0 to TypeNode.Count - 1 do
        if SameText(TypeNode[Index].Name, AKeyword) then
          Exit;
  { the routine's own, and its class's }
  if IsLocalName(AEditor, Caret.Line, AKeyword) then
    Exit;
  for var Index := 0 to Own.Root.Count - 1 do
  begin
    var Body := Own.Root[Index];
    if (Body.Kind = okRoutine) and (Pos('.', Body.Name) > 0) and (Body.Line <= Caret.Line + 1) and (Body.EndLine >= Caret.Line + 1) and
      Assigned(Shell.MemberOfIn(Shell.ContextOf(AEditor), Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1), AKeyword)) then
      Exit;
  end;
  var Units := UnitsDeclaring(AEditor, AKeyword);
  { one unit only, and not used already (a name in several is the user's choice: Find Unit) }
  if Length(Units) <> 1 then
    Exit;
  for var Used in Own.UsedUnits do
    if SameText(Used, Units[0]) then
      Exit;
  if Shell.AddUsesUnit(AEditor, Units[0], True) then
    Result := Units[0];
end;

procedure TIdeCodeInsight.CompletionInserted(const ASender: TObject; const AKeyword: string);
begin
  if ASender is TCodeEditor then
  begin
    { a tag in a /// comment: finished there (nothing for the uses) }
    if Shell.XmlDoc.DocCompletionTaken(TCodeEditor(ASender), AKeyword) then
      Exit;
    var Added := CompletionUsesUnit(TCodeEditor(ASender), AKeyword);
    if Added <> '' then
      Shell.Log(SRes(@SUnitAdded, [Added]));
  end;
end;

procedure TIdeCodeInsight.ToggleDeclarationCommand;
begin
  var Editor := Shell.ActiveEditor;
  if Editor = nil then
    Exit;
  var Line := Shell.OtherSideLine(Editor);
  if Line > 0 then
  begin
    Shell.RecordPlace;
    Editor.TextPosition := GetPosition(1, Line - 1);
    Editor.SetFocus;
  end;
end;

function TIdeCodeInsight.CompleteClass(AEditor: TCodeEditor): Integer;
begin
  Result := 0;
  if AEditor = nil then
    Exit;

  { in an interface: the accessors its properties name }
  var Added: Integer;
  var WithAccessors := CompleteInterfaceAccessors(AEditor.Text, AEditor.TextPosition.Line + 1, Added);
  if Added > 0 then
  begin
    ReplaceEditorText(AEditor, WithAccessors);
    Exit(Added);
  end;

  { in a class: its own members, then what its interfaces ask for - undone as one }
  AEditor.BeginUndoBlock;
  try
    var ClassName: string;
    Result := CompleteClassMembers(AEditor, ClassName);
    if ClassName = '' then
      Exit;
    var Implemented := ImplementInterfaces(AEditor.Text, ClassName, TypeFinder(AEditor), False, Added);
    if Added > 0 then
    begin
      ReplaceEditorText(AEditor, Implemented);
      Inc(Result, Added);
    end;
  finally
    AEditor.EndUndoBlock;
  end;
end;

function TIdeCodeInsight.CompleteClassMembers(AEditor: TCodeEditor; out AClassName: string): Integer;
begin
  Result := 0;
  AClassName := '';
  var Outline := ParseOutline(AEditor.Text);
  try
    var CaretLine := AEditor.TextPosition.Line + 1;
    { the class: the one the caret is in, or whose method body it is in }
    var ClassNode: TOutlineNode := nil;
    for var TypeNode in Outline.Types do
      if (TypeNode.Kind = okClass) and (TypeNode.Line <= CaretLine) and (TypeNode.EndLine >= CaretLine) then
        ClassNode := TypeNode;
    if ClassNode = nil then
      for var Index := 0 to Outline.Root.Count - 1 do
      begin
        var Body := Outline.Root[Index];
        if (Body.Kind = okRoutine) and (Body.Line <= CaretLine) and (Body.EndLine >= CaretLine) and (Pos('.', Body.Name) > 0) then
          ClassNode := Outline.FindType(Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1));
      end;
    if (ClassNode = nil) or (ClassNode.Kind <> okClass) then
      Exit;
    var ClassName := ClassNode.Name;
    AClassName := ClassName;
    var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
    var ClassIndent := Copy(Lines[ClassNode.Line - 1], 1, Length(Lines[ClassNode.Line - 1]) - Length(TrimLeft(Lines[ClassNode.Line - 1])));
    { the declarations to add to the class (private part) and the bodies to add (implementation) }
    var NewFields: TArray<string> := nil;
    var NewMethods: TArray<string> := nil;
    var NewBodies: TArray<string> := nil;
    var Has := function(const AName: string): Boolean
      begin
        Result := False;
        for var Member := 0 to ClassNode.Count - 1 do
          if SameText(ClassNode[Member].Name, AName) then
            Exit(True);
        for var Field in NewFields do
          if SameText(Field.Split([':'])[0].Trim, AName) then
            Exit(True);
      end;
    { properties' read / write names that are not there: F fields, Get/Set methods }
    var Tokens := Tokenize(string.Join(#10, Lines));
    for var Member := 0 to ClassNode.Count - 1 do
    begin
      var Prop := ClassNode[Member];
      if Prop.Kind <> okProperty then
        Continue;
      { its words, from its name to the ";" }
      var Words: TArray<string> := nil;
      var Depth := 0;
      var HasIndex := False;
      for var At := Max(0, TokenIndexAt(Tokens, Prop.Line, Prop.Column)) to High(Tokens) do
      begin
        if Tokens[At].IsWord('(') or Tokens[At].IsWord('[') then
          Inc(Depth)
        else if Tokens[At].IsWord(')') or Tokens[At].IsWord(']') then
          Dec(Depth)
        else if Tokens[At].IsWord(';') and (Depth = 0) then
          Break;
        HasIndex := HasIndex or ((Words <> nil) and Tokens[At].IsWord('index'));
        Words := Words + [Tokens[At].Text];
      end;
      { an array's or indexed one's accessors take the index too; one without a type has its ancestor's: not guessed }
      if HasIndex or (Prop.Detail = '') or (Length(Words) < 2) or (Words[1] = '[') then
        Continue;
      for var Word := 1 to High(Words) - 1 do
      begin
        var Accessor := Words[Word + 1];
        if not (SameText(Words[Word], 'read') or SameText(Words[Word], 'write')) or Has(Accessor) then
          Continue;
        { read FSize.X: a field's own field }
        if (Word + 2 <= High(Words)) and (Words[Word + 2] = '.') then
          Continue;
        if Accessor.StartsWith('F') or Accessor.StartsWith('f') then
          NewFields := NewFields + [Accessor + ': ' + Prop.Detail + ';']
        else if SameText(Words[Word], 'read') then
        begin
          NewMethods := NewMethods + ['function ' + Accessor + ': ' + Prop.Detail + ';'];
          NewBodies := NewBodies + ['function ' + ClassName + '.' + Accessor + ': ' + Prop.Detail + ';', 'begin', '', 'end;', ''];
          NewFields := NewFields + [Accessor + ':-'];
        end
        else
        begin
          NewMethods := NewMethods + ['procedure ' + Accessor + '(const AValue: ' + Prop.Detail + ');'];
          NewBodies := NewBodies + ['procedure ' + ClassName + '.' + Accessor + '(const AValue: ' + Prop.Detail + ');', 'begin', '', 'end;', ''];
          NewFields := NewFields + [Accessor + ':-'];
        end;
        Inc(Result);
      end;
    end;
    { declared methods without a body: an empty one }
    for var Member := 0 to ClassNode.Count - 1 do
    begin
      var Method := ClassNode[Member];
      if Method.Kind <> okMethod then
        Continue;
      var HasBody := False;
      for var Index := 0 to Outline.Root.Count - 1 do
        if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, ClassName + '.' + Method.Name) then
          HasBody := True;
      if HasBody then
        Continue;
      { its directives may be on the next line }
      var IsAbstract := False;
      for var Token in Tokenize(string.Join(#10, Copy(Lines, Method.Line - 1, Max(1, Method.EndLine - Method.Line + 1)))) do
        IsAbstract := IsAbstract or Token.IsWord('abstract');
      if IsAbstract then
        Continue;
      var Code := LowerCase(Trim(Lines[Method.Line - 1]));
      var Kind := 'procedure';
      for var Word in ['class function', 'class procedure', 'constructor', 'destructor', 'function', 'procedure'] do
        if Code.StartsWith(Word + ' ') then
        begin
          Kind := Word;
          Break;
        end;
      { the parameters' default values are not repeated in a body }
      var Detail := Method.Detail;
      NewBodies := NewBodies + [Kind + ' ' + ClassName + '.' + Method.Name + Detail + ';', 'begin', '', 'end;', ''];
      Inc(Result);
    end;
    if Result = 0 then
      Exit;
    { the bodies first (lower in the text): before initialization / finalization / the final end. }
    var InsertAt := Length(Lines) - 1;
    for var Index := High(Lines) downto 0 do
    begin
      var Code := LowerCase(Trim(Lines[Index]));
      if (Code = 'end.') or (Code = 'initialization') or (Code = 'finalization') then
        InsertAt := Index;
      if Code = 'initialization' then
        Break;
    end;
    if Length(NewBodies) > 0 then
      InsertLines(AEditor, InsertAt, NewBodies);
    { then the class's new members: private, after its line }
    var Declarations: TArray<string> := nil;
    for var Field in NewFields do
      if not Field.EndsWith(':-') then
        Declarations := Declarations + [ClassIndent + '    ' + Field];
    for var Method in NewMethods do
      Declarations := Declarations + [ClassIndent + '    ' + Method];
    if Length(Declarations) > 0 then
    begin
      var PrivateLine := -1;
      for var Index := ClassNode.Line to Min(ClassNode.EndLine - 1, High(Lines)) do
        if SameText(Trim(Lines[Index]), 'private') then
        begin
          PrivateLine := Index;
          Break;
        end;
      if PrivateLine >= 0 then
        InsertLines(AEditor, PrivateLine + 1, Declarations)
      else
        InsertLines(AEditor, ClassNode.Line, [ClassIndent + '  private'] + Declarations);
    end;
  finally
    Outline.Free;
  end;
end;

function TIdeCodeInsight.TypeFinder(AEditor: TCodeEditor): TTypeFinder;
begin
  var Start := KnownOutlines(AEditor);
  Result := function(const AName: string; out ALines: TArray<string>): TOutlineNode
    begin
      ALines := nil;
      var FoundIn: TOutline;
      Result := FindTypeDeep(AName, Start, FoundIn);
      if Assigned(Result) then
        ALines := UnitLines(FoundIn.UnitName);
    end;
end;

function TIdeCodeInsight.ImplementersBehind(AEditor: TCodeEditor; const AInterface: string;
  out ANames: TArray<string>): TArray<TCodePlace>;
begin
  Result := nil;
  ANames := nil;
  var Find := TypeFinder(AEditor);
  for var Source in Shell.ProjectArea.ProjectSources do
  begin
    var Outline := Outlines.Outline(Source.FileName, Shell.UnitText(Source.FileName));
    for var TypeNode in Outline.Types do
    begin
      { a class naming more than its ancestor }
      if (TypeNode.Kind <> okClass) or (Length(TypeBases(TypeNode.Detail)) < 2) then
        Continue;
      var Behind := False;
      for var Gap in InterfaceGaps(TypeNode, Find) do
        if SameText(Gap.InterfaceName, AInterface) then
          Behind := True;
      if not Behind then
        Continue;
      var Place: TCodePlace;
      Place.FileName := Source.FileName;
      Place.Line := TypeNode.Line;
      Place.Column := TypeNode.Column;
      Result := Result + [Place];
      ANames := ANames + [TypeNode.Name];
    end;
  end;
end;

function TIdeCodeInsight.InterfaceDiagnostics(AEditor: TCodeEditor; const AFileName: string): TArray<TDiagnostic>;
begin
  Result := nil;
  if not ',.pas,.fpr,.dpr,'.Contains(',' + LowerCase(ExtractFileExt(AFileName)) + ',') then
    Exit;

  { its own outline: the cache's entry for the file may be made again from another text (the file's tab or disk,
    when this editor is not its tab) while the project's outlines are looked through }
  var Outline := ParseOutline(AEditor.Text);
  try
    Result := InterfaceDiagnosticsOf(AEditor, AFileName, Outline);
  finally
    Outline.Free;
  end;
end;

function TIdeCodeInsight.InterfaceDiagnosticsOf(AEditor: TCodeEditor; const AFileName: string;
  AOutline: TOutline): TArray<TDiagnostic>;
begin
  Result := nil;
  var Find := TypeFinder(AEditor);
  for var TypeNode in AOutline.Types do
  begin
    var Message_ := '';
    var Code := '';
    if (TypeNode.Kind = okClass) and (Length(TypeBases(TypeNode.Detail)) >= 2) then
    begin
      var Names: TArray<string> := nil;
      for var Gap in InterfaceGaps(TypeNode, Find) do
      begin
        var MemberName := Gap.InterfaceName + '.' + Gap.Member.Name;
        Names := Names + [if Gap.Kind = igDifferent then Format(SRes(@SInterfaceMemberDifferent), [MemberName]) else MemberName];
      end;
      if Length(Names) > 0 then
      begin
        Message_ := Format(SRes(@SInterfaceGaps), [TypeNode.Name, string.Join(', ', Names)]);
        Code := 'interface-gap';
      end;
    end
    else if TypeNode.Kind = okInterface then
    begin
      var Names: TArray<string>;
      var Places := ImplementersBehind(AEditor, TypeNode.Name, Names);
      { the classes of this very file are marked at themselves }
      var Elsewhere: TArray<string> := nil;
      for var Index := 0 to High(Places) do
        if not SameText(Places[Index].FileName, AFileName) then
          Elsewhere := Elsewhere + [Names[Index]];
      if Length(Elsewhere) > 0 then
      begin
        Message_ := Format(SRes(@SInterfaceImplementersBehind), [string.Join(', ', Elsewhere)]);
        Code := 'interface-implementers';
      end;
    end;
    if Message_ = '' then
      Continue;

    var Diagnostic: TDiagnostic;
    Diagnostic.FileName := AFileName;
    Diagnostic.Line := TypeNode.Line;
    Diagnostic.Column := TypeNode.Column;
    Diagnostic.Severity := 'warning';
    Diagnostic.Message := Message_;
    Diagnostic.Code := Code;
    Result := Result + [Diagnostic];
  end;
end;

function TIdeCodeInsight.ImplementInterfacesAt(AEditor: TCodeEditor; ALine0: Integer; ACopyProperties: Boolean): Integer;
begin
  Result := 0;
  var Outline := ParseOutline(AEditor.Text);
  try
    var ClassName := '';
    for var TypeNode in Outline.Types do
      if (TypeNode.Kind = okClass) and (TypeNode.Line <= ALine0 + 1) and (TypeNode.EndLine >= ALine0 + 1) then
        ClassName := TypeNode.Name;
    if ClassName = '' then
      Exit;
    var Implemented := ImplementInterfaces(AEditor.Text, ClassName, TypeFinder(AEditor), ACopyProperties, Result);
    if Result > 0 then
      ReplaceEditorText(AEditor, Implemented);
  finally
    Outline.Free;
  end;
end;

function TIdeCodeInsight.UpdateImplementers(AEditor: TCodeEditor; ALine0: Integer): Integer;
begin
  Result := 0;
  var InterfaceName := '';
  var Outline := ParseOutline(AEditor.Text);
  try
    for var TypeNode in Outline.Types do
      if (TypeNode.Kind = okInterface) and (TypeNode.Line <= ALine0 + 1) and (TypeNode.EndLine >= ALine0 + 1) then
        InterfaceName := TypeNode.Name;
  finally
    Outline.Free;
  end;
  if InterfaceName = '' then
    Exit;

  var Names: TArray<string>;
  var Places := ImplementersBehind(AEditor, InterfaceName, Names);
  var Find := TypeFinder(AEditor);
  for var Index := 0 to High(Places) do
  begin
    var Added: Integer;
    var Text := ImplementInterfaces(Shell.UnitText(Places[Index].FileName), Names[Index], Find, False, Added);
    if Added = 0 then
      Continue;
    Shell.SetUnitText(Places[Index].FileName, Text, False);
    Inc(Result);
  end;
end;

function TIdeCodeInsight.ProjectSymbols(out APlaces: TArray<TCodePlace>): TArray<string>;
begin
  { collected in locals (a closure cannot hold the results) }
  var Names: TArray<string> := nil;
  var Places: TArray<TCodePlace> := nil;
  for var FileName in Shell.SearchFiles('*.pas;*.fpr;*.dpr', Shell.FFolder) do
  begin
    var Outline := Outlines.Outline(FileName, Shell.UnitText(FileName));
    var UnitLabel := '  - ' + ExtractFileName(FileName);
    var AddPlace := procedure(const AText: string; ANode: TOutlineNode)
      begin
        var Place: TCodePlace;
        Place.FileName := FileName;
        Place.Line := ANode.Line;
        Place.Column := ANode.Column;
        Names := Names + [AText + UnitLabel];
        Places := Places + [Place];
      end;
    for var TypeNode in Outline.Types do
    begin
      AddPlace(TypeNode.Name, TypeNode);
      for var Index := 0 to TypeNode.Count - 1 do
        if TypeNode[Index].Kind in [okMethod, okProperty, okField] then
          AddPlace(TypeNode.Name + '.' + TypeNode[Index].Name, TypeNode[Index]);
    end;
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[Index];
      { a routine once (a unit's interface declaration, a program's body), the variables and constants }
      if ((Node.Kind = okRoutine) and (Pos('.', Node.Name) = 0) and ((Outline.UnitKind <> 'unit') or not Node.InImplementation)) or
        (Node.Kind in [okVar, okConst]) then
        AddPlace(Node.Name, Node);
    end;
  end;
  Result := Names;
  APlaces := Places;
end;

procedure TIdeCodeInsight.FindSymbolCommand;
begin
  var Places: TArray<TCodePlace>;
  var Names := ProjectSymbols(Places);
  if Length(Names) = 0 then
    Exit;
  var Index := Shell.ChooseFrom(PlainCaption(SRes(@SCmdSearchFindSymbol)), Names);
  if (Index >= 0) and (Index <= High(Places)) then
  begin
    Shell.RecordPlace;
    Shell.GoToPlace(Places[Index]);
  end;
end;

procedure TIdeCodeInsight.CompletionExecute(const ASender: TObject; var AParams: TCompletionProposalParams);

  procedure AddItem(const AKeyword, ADescription: string; const ADetail: string = '');
  begin
    for var Index := 0 to AParams.Items.Count - 1 do
      if SameText(AParams.Items[Index].Keyword, AKeyword) then
        Exit;
    var Item: TTextEditorCompletionProposalItem := Default(TTextEditorCompletionProposalItem);
    { no snippet (Default left 0: the first snippet - accepting a name went for snippet 0, EListError) }
    Item.SnippetIndex := -1;
    Item.Keyword := AKeyword;
    Item.Description := ADescription;
    Item.Detail := ADetail;
    AParams.Items.Add(Item);
  end;

begin
  var Editor := if ASender is TCodeEditor then TCodeEditor(ASender) else nil;
  { in a /// comment after "<" or name=": the tags or the parameters only }
  if Assigned(Editor) then
  begin
    var InDoc: Boolean;
    var DocItems := Shell.XmlDoc.DocCompletions(Editor, InDoc);
    if InDoc then
    begin
      AParams.Options.ParseItemsFromText := False;
      AParams.Options.AddHighlighterKeywords := False;
      AParams.Options.AddSnippets := False;
      AParams.Items.Clear;
      for var DocItem in DocItems do
        AddItem(DocItem, '');
      Exit;
    end;
  end;
  { after "[" in a unit of tests: what makes a method a test }
  if Assigned(Editor) and (Editor.TextPosition.Line < Editor.Lines.Count) and
    TRegEx.IsMatch(Copy(Editor.Lines[Editor.TextPosition.Line], 1, Max(0, Editor.TextPosition.Char - 1)), '^\s*\[(\s*\w+(\([^)]*\))?\s*,\s*)*\w*$') and
    Editor.Text.ToLower.Contains('lumitests') then
  begin
    AParams.Options.ParseItemsFromText := False;
    AParams.Options.AddHighlighterKeywords := False;
    AParams.Options.AddSnippets := False;
    AParams.Items.Clear;
    for var Name in ['Tests', 'Test', 'TestData', 'TestDataFrom', 'TestDataFile', 'Setup', 'TearDown', 'SetupAll', 'TearDownAll',
      'Ignore', 'MayLeak'] do
      AddItem(Name, '');
    Exit;
  end;
  { inside a property's declaration: read, stored, default ..., and what those two can be given }
  if Assigned(Editor) then
  begin
    var Place: TPropertyWordsPlace;
    var PropertyType: string;
    var Words := PropertyWords(Editor.Text, Editor.TextPosition.Line, Editor.TextPosition.Char - 1, Place, PropertyType);
    if (Place = pwValues) and (Words = nil) then
      for var Outline in KnownOutlines(Editor) do
      begin
        var TypeNode := Outline.FindType(PropertyType);
        if (TypeNode = nil) or (TypeNode.Kind <> okEnum) then
          Continue;
        for var I := 0 to TypeNode.Count - 1 do
          Words := Words + [TypeNode[I].Name + '|' + TypeNode.Name];
        Break;
      end;
    if Words <> nil then
    begin
      AParams.Options.ParseItemsFromText := False;
      AParams.Options.AddHighlighterKeywords := False;
      AParams.Options.AddSnippets := False;
      AParams.Options.SortByKeyword := False;
      AParams.Items.Clear;
      for var Each in Words do
        AddItem(Each.Split(['|'])[0], Each.Split(['|'])[1]);
      Exit;
    end;
  end;
  { after "X." (and the start of a name): X's members only }
  if Assigned(Editor) then
  begin
    var Caret := Editor.TextPosition;
    var LineText := if Caret.Line < Editor.Lines.Count then Editor.Lines[Caret.Line] else '';
    var Before := Copy(LineText, 1, Max(0, Caret.Char - 1));
    var At := Length(Before);
    while (At > 0) and CharInSet(Before[At], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
      Dec(At);
    { a member to set or to test: "X with (|", "X is TFoo (|" }
    var Qualifier := Shell.MemberQualifierAt(Editor, Caret.Line + 1, At + 1);
    if (Qualifier <> '') or (At > 0) and (Before[At] = '.') then
    begin
      { the whole chain before the dot: A.B[1].C. }
      if Qualifier = '' then
        Qualifier := ChainBefore(Before, At);
      if Qualifier <> '' then
      begin
        var Members := MemberCompletions(Editor, Qualifier, Caret.Line + 1);
        if Length(Members) > 0 then
        begin
          { the members only: not the text's words nor the keywords the editor adds after }
          AParams.Options.ParseItemsFromText := False;
          AParams.Options.AddHighlighterKeywords := False;
          AParams.Items.Clear;
          { the signature and the description in their columns (user 2026-12-07: descriptions in the completion) }
          AParams.Options.ShowDescription := True;
          for var Member in Members do
          begin
            var Parts := Member.Split(['|']);
            AddItem(Parts[0], Parts[1], if Length(Parts) > 2 then Parts[2] else '');
          end;
          Exit;
        end;
      end;
    end;
  end;
  { the project's units }
  if Shell.FFolder <> '' then
    for var UnitFile in Shell.ProjectArea.ProjectUnits do
      AddItem(ChangeFileExt(ExtractFileName(UnitFile), ''), 'unit');
  { the components a form can use }
  for var ComponentClass in RegisteredFormClasses do
    AddItem(ComponentClass.ClassName, 'class');
  { the known units' types, routines, variables and constants (the code insight's outlines), with what their
    comments say }
  AParams.Options.ShowDescription := True;
  if Assigned(Editor) then
    for var Outline in KnownOutlines(Editor) do
    begin
      for var TypeNode in Outline.Types do
        AddItem(TypeNode.Name, Outline.UnitName, DeclarationSummary(Outline, TypeNode));
      for var Index := 0 to Outline.Root.Count - 1 do
      begin
        var Node := Outline.Root[Index];
        if ((Node.Kind = okRoutine) and (Pos('.', Node.Name) = 0)) or (Node.Kind in [okVar, okConst]) then
          AddItem(Node.Name, Outline.UnitName, DeclarationSummary(Outline, Node));
      end;
    end;
  { the plugins' providers for the file (ICodeInsightProvider) }
  if Assigned(Editor) then
  begin
    var Caret := Editor.TextPosition;
    for var Provided in PluginCompletionItems(Shell.ModuleApi.PathOf(Editor), Caret.Line + 1, Caret.Char,
      if Caret.Line < Editor.Lines.Count then Editor.Lines[Caret.Line] else '') do
      AddItem(Provided.Split(['|'])[0], Copy(Provided, Pos('|', Provided) + 1, MaxInt));
  end;
end;

{ every block of a Pascal text closed by its end: begin, try, case, asm, record, class, object, interface - the
  comments and strings skipped. A class's sections (published, private ...) do not close it; a case of a record's
  variant part has no end of its own; "class of", "of object", a forward "= class;" and "class function" open
  nothing. A program's or a library's end. closes its main begin (its heading anywhere in the text). }
function BlocksClosed(const AText: string): Boolean;
var
  Words: TArray<string>;

  procedure AddWord(const AWord: string);
  begin
    Words := Words + [LowerCase(AWord)];
  end;

begin
  Words := nil;
  var Index := 1;
  var TextLength := Length(AText);
  while Index <= TextLength do
  begin
    var Ch := AText[Index];
    if (Ch = '{') and not IsBodyBrace(AText, Index) then
    begin
      while (Index <= TextLength) and (AText[Index] <> '}') do
        Inc(Index);
      Inc(Index);
    end
    else if (Ch = '(') and (Index < TextLength) and (AText[Index + 1] = '*') then
    begin
      Inc(Index, 2);
      while (Index < TextLength) and not ((AText[Index] = '*') and (AText[Index + 1] = ')')) do
        Inc(Index);
      Inc(Index, 2);
    end
    else if (Ch = '/') and (Index < TextLength) and (AText[Index + 1] = '/') then
    begin
      while (Index <= TextLength) and (AText[Index] <> #10) do
        Inc(Index);
    end
    else if Ch = '''' then
    begin
      Inc(Index);
      while (Index <= TextLength) and (AText[Index] <> '''') and (AText[Index] <> #10) do
        Inc(Index);
      Inc(Index);
    end
    else if CharInSet(Ch, ['A'..'Z', 'a'..'z', '_']) then
    begin
      var Start := Index;
      while (Index <= TextLength) and CharInSet(AText[Index], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(Index);
      AddWord(Copy(AText, Start, Index - Start));
    end
    else
    begin
      if CharInSet(Ch, ['=', ';', '(', ':', '.']) then
        AddWord(Ch);
      Inc(Index);
    end;
  end;

  { a program's or a library's heading (program Name;): its end. closes the main begin }
  var MainHasEnd := False;
  for var At := 0 to High(Words) - 2 do
    if ((Words[At] = 'program') or (Words[At] = 'library')) and (Words[At + 2] = ';') then
      MainHasEnd := True;
  var Open: TArray<string> := nil;
  for var At := 0 to High(Words) do
  begin
    var Word := Words[At];
    var Before := if At > 0 then Words[At - 1] else '';
    var After := if At < High(Words) then Words[At + 1] else '';
    var Opens := False;
    if (Word = 'begin') or (Word = 'try') or (Word = 'asm') or (Word = 'record') then
      Opens := True
    else if Word = 'case' then
      Opens := (Length(Open) = 0) or (Open[High(Open)] <> 'record')
    else if (Word = 'class') or (Word = 'object') or (Word = 'interface') or (Word = 'dispinterface') then
      Opens := (Before = '=') and (After <> ';') and (After <> 'of');
    if Opens then
      Open := Open + [Word]
    else if Word = 'end' then
    begin
      { the unit's own end. closes nothing (a program's closes its main begin) }
      if (After = '.') and not MainHasEnd then
        Continue;
      if Length(Open) = 0 then
        Continue;
      SetLength(Open, Length(Open) - 1);
    end;
  end;
  Result := Length(Open) = 0;
end;

function TIdeCodeInsight.CompleteBlockEnd(AEditor: TCodeEditor): Boolean;

  function IndentOf(const ALine: string): string;
  begin
    Result := Copy(ALine, 1, Length(ALine) - Length(TrimLeft(ALine)));
  end;

begin
  Result := False;
  var Caret := AEditor.TextPosition;
  if (Caret.Line < 1) or (Caret.Line >= AEditor.Lines.Count) then
    Exit;
  var Opening := AEditor.Lines[Caret.Line - 1];
  var Code := LowerCase(Trim(Opening));
  { the line opens a block: ends with begin, "case ... of", "= record", "= class" (with or without ancestors) }
  var Opens := (Code = 'begin') or Code.EndsWith(' begin') or (Code.StartsWith('case ') and Code.EndsWith(' of')) or
    Code.EndsWith('= record') or Code.EndsWith('= packed record') or Code.EndsWith('= class') or
    (Code.Contains('= class(') and Code.EndsWith(')'));
  if not Opens then
    Exit;
  var Indent := IndentOf(Opening);
  { already closed: every block of the text has its end (as Delphi decides - not by the indents: a class's
    published is at its indent) }
  if BlocksClosed(AEditor.Text) then
    Exit;
  { the end, under the caret's line; the caret stays where it is }
  InsertLines(AEditor, Caret.Line + 1, [Indent + 'end;']);
  AEditor.TextPosition := Caret;
  Result := True;
end;

end.
