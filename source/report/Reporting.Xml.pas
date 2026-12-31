unit Reporting.Xml;

{ A report template as an XML document: the form a template's file has. One file holds all of the report - its meta
  information, parameters, data module (connections and queries), dialog, styles, script, bands and sample data.

    <?xml version="1.0" encoding="UTF-8"?>
    <report xmlns="https://lumistudio.dev/schema/report/1" version="1" paper="A4">
      <meta><title>..</title><author>..</author><created>2026-12-25T09:00:00+09:00</created> ..</meta>
      <parameters><parameter name="from" kind="date"/></parameters>
      <connections><connection name="main" driver="postgreSQL" server=".."/></connections>
      <queries><query name="sales" connection="main"><sql><![CDATA[select ..]]></sql></query></queries>
      <dialog caption=".."><controls><control kind="date" parameter="from" left="100" top="34"/></controls></dialog>
      (several dialogs: <dialogs><dialog name="..">..</dialog><dialog name="..">..</dialog></dialogs>)
      <bands><band type="data" table="sales"><items><item type="text" text="[name]"/></items></band></bands>
    </report>

  The rules are few. An element is an element of the template and its attributes are its properties, named as in
  the JSON form. Lines of text (a script, an SQL statement, conditions) are a child element with the lines in a
  CDATA section. A list of elements is a child named in the plural with one child for each. The meta information is
  the child "meta", an element for each piece. ReportXmlSchema gives the XSD of all this, made from the classes
  themselves. The same template in JSON is still read. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json;
{$ENDREGION}

const
  ReportXmlNamespace = 'https://lumistudio.dev/schema/report/1';
  { the pieces of meta information, as the properties of the document are named in JSON }
  ReportMetaNames: array[0..8] of string = ('title', 'author', 'company', 'description', 'keywords', 'created',
    'modified', 'generator', 'revision');

type
  EReportXml = class(Exception);

{ a template's JSON form as the XML document }
function ReportJsonToXml(ARoot: TJsonObject): string;
{ the XML document as the JSON form, which the caller frees; raises EReportXml when it is not a report's document }
function ReportXmlToJson(const AXml: string): TJsonObject;
{ True: the text is an XML document, by its first letter }
function IsReportXml(const AText: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Xml;
{$ENDREGION}

resourcestring
  SXmlNotReport = '리포트 템플릿의 XML 문서가 아닙니다 (루트 요소가 report 가 아닙니다)';
  SXmlBadSample = 'sampleData 가 JSON 객체가 아닙니다';

const
  { a list of elements and what each of them is called }
  Plurals: array[0..10, 0..1] of string = (('parameters', 'parameter'), ('connections', 'connection'),
    ('queries', 'query'), ('styles', 'style'), ('bands', 'band'), ('items', 'item'), ('controls', 'control'),
    ('dialogs', 'dialog'),
    ('columns', 'column'), ('rows', 'row'), ('cells', 'cell'));
  { a set: its members in one attribute, with spaces between }
  SetNames: array[0..0] of string = ('frame');
  { numbers in one attribute, with spaces between; a list of elements when one of them is more than its number }
  NumberLists: array[0..0] of string = ('columns');

function IsReportXml(const AText: string): Boolean;
begin
  Result := TrimLeft(AText).StartsWith('<');
end;

function SingularOf(const APlural: string): string;
begin
  for var I := 0 to High(Plurals) do
    if Plurals[I, 0] = APlural then
      Exit(Plurals[I, 1]);
  Result := '';
end;

function IsIn(const AName: string; const ANames: array of string): Boolean;
begin
  Result := False;
  for var Known in ANames do
    Result := Result or (Known = AName);
end;

function ScalarText(AItem: PJsonDataValue): string;
begin
  case AItem.Typ of
    jdtBool: Result := if AItem.BoolValue then 'true' else 'false';
    jdtFloat: Result := FloatToStr(AItem.FloatValue, TFormatSettings.Invariant);
  else
    Result := AItem.Value;
  end;
end;

{$REGION 'to XML'}
function HasObjects(AMembers: TJsonArray): Boolean;
begin
  Result := False;
  for var I := 0 to AMembers.Count - 1 do
    Result := Result or (AMembers.Types[I] = jdtObject);
end;

procedure WriteObject(ASource: TJsonObject; ANode: TXmlNode; AIsRoot: Boolean);
begin
  var Meta: TXmlNode;
  var HasMeta := False;

  { the attributes first, as they stand in the object; then the children }
  for var Pass := 0 to 1 do
    for var I := 0 to ASource.Count - 1 do
    begin
      var Key := ASource.Names[I];
      var Item := ASource.Items[I];

      if AIsRoot and (Key = 'report') then
      begin
        if Pass = 0 then
          ANode.SetAttr('version', ScalarText(Item));
        Continue;
      end;

      if AIsRoot and IsIn(Key, ReportMetaNames) and not (Item.Typ in [jdtArray, jdtObject]) then
      begin
        if Pass = 1 then
        begin
          if not HasMeta then
          begin
            Meta := ANode.PrependChild('meta');
            HasMeta := True;
          end;
          Meta.AppendChild(Key).Text := ScalarText(Item);
        end;
        Continue;
      end;

      case Item.Typ of
        jdtObject:
          if Pass = 1 then
            if Key = 'sampleData' then
            begin
              var Sample := ANode.AppendChild(Key);
              Sample.SetAttr('format', 'json');
              Sample.AppendCData(Item.ObjectValue.ToJSON(False));
            end
            else
              WriteObject(Item.ObjectValue, ANode.AppendChild(Key), False);

        jdtArray:
          begin
            var Members := Item.ArrayValue;
            var Singular := SingularOf(Key);
            if IsIn(Key, SetNames) or IsIn(Key, NumberLists) and not HasObjects(Members) then
            begin
              if Pass = 0 then
              begin
                var Joined := '';
                for var J := 0 to Members.Count - 1 do
                  Joined := Joined + (if J = 0 then '' else ' ') + ScalarText(Members.Items[J]);
                ANode.SetAttr(Key, Joined);
              end;
            end
            else if Pass = 1 then
              if Singular <> '' then
              begin
                var List := ANode.AppendChild(Key);
                for var J := 0 to Members.Count - 1 do
                  if Members.Types[J] = jdtObject then
                    WriteObject(Members.O[J], List.AppendChild(Singular), False)
                  else if IsIn(Key, NumberLists) then
                    List.AppendChild(Singular).SetAttr('width', ScalarText(Members.Items[J]));
              end
              else
              begin
                { lines of text, as they are }
                var Lines := '';
                for var J := 0 to Members.Count - 1 do
                  Lines := Lines + (if J = 0 then '' else #10) + ScalarText(Members.Items[J]);
                { what would end the section inside the text is the XML writer's to split }
                ANode.AppendChild(Key).AppendCData(Lines);
              end;
          end;

        jdtNone:
          ;
      else
        if Pass = 0 then
          ANode.SetAttr(Key, ScalarText(Item));
      end;
    end;
end;

function ReportJsonToXml(ARoot: TJsonObject): string;
begin
  var Document := TXMLDocument.New;
  var Root := Document.DocumentNode.AppendChild('report');
  Root.SetAttr('xmlns', ReportXmlNamespace);
  WriteObject(ARoot, Root, True);
  { the declaration names the encoding the file is written in }
  Result := '<?xml version="1.0" encoding="UTF-8"?>' + #10 + Document.SaveToString([xsoIndent, xsoNoDecl]);
end;
{$ENDREGION}

{$REGION 'from XML'}
{ the text of an element: its text and CDATA children, one after the other }
function WholeText(const ANode: TXmlNode): string;
begin
  Result := '';
  var HasParts := False;
  var Part := ANode.FirstChild;
  while Part.IsAssigned do
  begin
    if Part.Kind in [xnkPCData, xnkCData] then
    begin
      Result := Result + Part.GetValue;
      HasParts := True;
    end;
    Part := Part.NextSibling;
  end;
  if not HasParts then
    Result := ANode.Text;
end;

function HasElements(const ANode: TXmlNode): Boolean;
begin
  Result := False;
  var Part := ANode.FirstChild;
  while Part.IsAssigned and not Result do
  begin
    Result := Part.Kind = xnkElement;
    Part := Part.NextSibling;
  end;
end;

{ a name without the prefix of a namespace }
function LocalName(const AName: string): string;
begin
  Result := Copy(AName, Pos(':', AName) + 1, MaxInt);
end;

procedure ReadObject(const ANode: TXmlNode; ATarget: TJsonObject; AIsRoot: Boolean);
begin
  for var I := 0 to ANode.AttrCount - 1 do
  begin
    var Key := ANode.AttrNameAt(I);
    var Value := ANode.GetAttr(Key);
    if (Key = 'xmlns') or Key.StartsWith('xmlns:') or Key.StartsWith('xsi:') then
      Continue;

    if AIsRoot and (Key = 'version') then
      ATarget.I['report'] := StrToIntDef(Value, 0)
    else if IsIn(Key, NumberLists) then
    begin
      var Numbers := ATarget.A[Key];
      for var Part in Value.Split([' ', ','], TStringSplitOptions.ExcludeEmpty) do
      begin
        var Number: Double := StrToFloatDef(Part, 0, TFormatSettings.Invariant);
        Numbers.Add(Number);
      end;
    end
    else
      { as text: the property that takes it knows what it is }
      ATarget.S[Key] := Value;
  end;

  var Child := ANode.FirstChild;
  while Child.IsAssigned do
  begin
    if Child.Kind = xnkElement then
    begin
      var Key := LocalName(Child.Name);
      if AIsRoot and (Key = 'meta') then
      begin
        var Piece := Child.FirstChild;
        while Piece.IsAssigned do
        begin
          if Piece.Kind = xnkElement then
            ATarget.S[LocalName(Piece.Name)] := WholeText(Piece);
          Piece := Piece.NextSibling;
        end;
      end
      else if Key = 'sampleData' then
      begin
        var Sample := TJsonBaseObject.Parse(WholeText(Child));
        try
          if not (Sample is TJsonObject) then
            raise EReportXml.Create(SRes(@SXmlBadSample));
          ATarget.O[Key].Assign(TJsonObject(Sample));
        finally
          Sample.Free;
        end;
      end
      else if SingularOf(Key) <> '' then
      begin
        var List := ATarget.A[Key];
        var Member := Child.FirstChild;
        while Member.IsAssigned do
        begin
          if Member.Kind = xnkElement then
            ReadObject(Member, List.AddObject, False);
          Member := Member.NextSibling;
        end;
      end
      else if HasElements(Child) or (Child.AttrCount > 0) then
        ReadObject(Child, ATarget.O[Key], False)
      else
      begin
        var Lines := ATarget.A[Key];
        var Text := WholeText(Child).Replace(#13#10, #10).Replace(#13, #10);
        if Text <> '' then
          for var Line in Text.Split([#10]) do
            Lines.Add(Line);
      end;
    end;
    Child := Child.NextSibling;
  end;
end;

function ReportXmlToJson(const AXml: string): TJsonObject;
begin
  var Document := TXMLDocument.New;
  try
    Document.LoadFromString(AXml);
  except
    on Error: Exception do
      raise EReportXml.Create(Error.Message);
  end;

  var Root := Document.Root;
  if not Root.IsAssigned or (LocalName(Root.Name) <> 'report') then
    raise EReportXml.Create(SRes(@SXmlNotReport));

  Result := TJsonObject.Create;
  try
    ReadObject(Root, Result, True);
  except
    Result.Free;
    raise;
  end;
end;
{$ENDREGION}

var
  ReportingXmlResStrings: array[0..1] of TResStringItem;

initialization
  ReportingXmlResStrings[0].Res := @SXmlNotReport; ReportingXmlResStrings[0].Name := 'SXmlNotReport';
  ReportingXmlResStrings[1].Res := @SXmlBadSample; ReportingXmlResStrings[1].Name := 'SXmlBadSample';
  RegisterLangStrings('Reporting.Xml', ReportingXmlResStrings);

finalization
  UnregisterLangStrings(ReportingXmlResStrings);

end.
