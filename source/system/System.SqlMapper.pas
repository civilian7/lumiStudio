unit System.SqlMapper;

(* The 2-way SQL face of a MyBatis mapper: a .sql file that runs as it is in any SQL tool (the sample values stand
  where the parameters go) and, converted, is the mapper XML's statement the engine runs. One file is one statement;
  the folder is the namespace, the file name the id (shop\find.sql -> shop.find).

    -- @databaseId postgresql                  (header lines, optional: databaseId)
    SELECT Id, Name FROM Customer
    WHERE 1 = 1
    /*%if city != null */
      AND City = /* city:String */'Seoul'      (a parameter: its sample value is dropped, :Type is javaType)
    /*%end*/
    AND Id IN /*%for one : ids */ /* one:Long */1 /*%end*/    (foreach: a separator of commas)
    ORDER BY /*$ column */Name                (direct substitution: ${column}, checked at run time)

  The kind of the statement is its first word (SELECT/WITH, INSERT, UPDATE, DELETE). *)

interface

uses
  System.SysUtils, System.Classes;

/// <summary>The statement element (<c>&lt;select id=..&gt;</c> ...) of one .sql text. Raises Exception for a
/// directive that does not close or an unknown one.</summary>
function SqlToMapperStatement(const AId, ASql: string): string;

/// <summary>The mapper XML of the .sql files of AFolder (not its subfolders): namespace = the folder's name.</summary>
function SqlFolderToMapperXml(const AFolder: string): string;

implementation

uses
  System.IOUtils, System.Types, System.StrUtils, System.Generics.Collections, System.RegularExpressions;

function XmlEscape(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;');
end;

function XmlAttribute(const AText: string): string;
begin
  Result := XmlEscape(AText).Replace('"', '&quot;');
end;

// The sample value after a parameter comment: a string, a number, a word (NULL, true) or a parenthesised list.
function SampleLength(const ASql: string; AFrom: Integer): Integer;
begin
  var Sample := TRegEx.Match(Copy(ASql, AFrom, MaxInt),
    '^(?:''(?:[^'']|'''')*''|-?\d+(?:\.\d+)?|\([^)]*\)|[A-Za-z_]\w*)');
  if Sample.Success then
    Result := Sample.Length
  else
    Result := 0;
end;

function SqlToMapperStatement(const AId, ASql: string): string;
begin
  var DatabaseId := '';
  var Lines := TStringList.Create;
  try
    Lines.Text := ASql;
    while (Lines.Count > 0) and (Trim(Lines[0]).StartsWith('-- @') or (Trim(Lines[0]) = '')) do
    begin
      var Header := Trim(Lines[0]);
      if SameText(Copy(Header, 1, 15), '-- @databaseId ') then
        DatabaseId := Trim(Copy(Header, 16, MaxInt));
      Lines.Delete(0);
    end;
    var Sql := Trim(Lines.Text);
    while Sql.EndsWith(';') do
      Sql := Trim(Copy(Sql, 1, Length(Sql) - 1));

    var Body := '';
    var Open: TArray<string> := nil;
    var I := 1;
    while I <= Length(Sql) do
    begin
      if (Sql[I] = '/') and (I < Length(Sql)) and (Sql[I + 1] = '*') then
      begin
        var CloseAt := PosEx('*/', Sql, I + 2);
        if CloseAt = 0 then
          raise Exception.Create(AId + ': a comment is not closed');
        var Text := Trim(Copy(Sql, I + 2, CloseAt - I - 2));
        var After := CloseAt + 2;
        if Text.StartsWith('%if ') then
        begin
          Body := Body + '<if test="' + XmlAttribute(Trim(Copy(Text, 5, MaxInt))) + '">';
          Open := Open + ['if'];
        end
        else if Text.StartsWith('%for ') then
        begin
          var ForHead := TRegEx.Match(Trim(Copy(Text, 6, MaxInt)), '^(\w+)\s*:\s*(\w+)$');
          if not ForHead.Success then
            raise Exception.Create(AId + ': /*%for item : collection */ expected, found /*' + Text + '*/');
          Body := Body + '<foreach collection="' + ForHead.Groups[2].Value + '" item="' + ForHead.Groups[1].Value +
            '" separator=",">';
          Open := Open + ['foreach'];
        end
        else if Text = '%end' then
        begin
          if Length(Open) = 0 then
            raise Exception.Create(AId + ': /*%end*/ without /*%if*/ or /*%for*/');
          Body := Body + '</' + Open[High(Open)] + '>';
          SetLength(Open, Length(Open) - 1);
        end
        else if Text.StartsWith('%') then
          raise Exception.Create(AId + ': unknown directive /*' + Text + '*/')
        else if Text.StartsWith('$') and TRegEx.IsMatch(Trim(Copy(Text, 2, MaxInt)), '^\w+$') then
        begin
          Body := Body + '${' + Trim(Copy(Text, 2, MaxInt)) + '}';
          Inc(After, SampleLength(Sql, After));
        end
        else
        begin
          var Param := TRegEx.Match(Text, '^(\w+)(?:\s*:\s*(\w+))?$');
          if Param.Success then
          begin
            Body := Body + '#{' + Param.Groups[1].Value;
            if (Param.Groups.Count > 2) and (Param.Groups[2].Value <> '') then
              Body := Body + ',javaType=' + Param.Groups[2].Value;
            Body := Body + '}';
            Inc(After, SampleLength(Sql, After));
          end
          else
            Body := Body + XmlEscape(Copy(Sql, I, CloseAt + 2 - I));
        end;
        I := After;
      end
      else
      begin
        Body := Body + XmlEscape(Sql[I]);
        Inc(I);
      end;
    end;
    if Length(Open) > 0 then
      raise Exception.Create(AId + ': /*%' + Open[High(Open)] + ' */ is not closed with /*%end*/');

    var Kind := 'select';
    var First := TRegEx.Match(Sql, '^(?:\s|--[^\n]*\n|/\*.*?\*/)*(\w+)', [roSingleLine]);
    if First.Success then
    begin
      var Word := LowerCase(First.Groups[1].Value);
      if (Word = 'insert') or (Word = 'update') or (Word = 'delete') then
        Kind := Word;
    end;
    Result := '<' + Kind + ' id="' + XmlAttribute(AId) + '"';
    if DatabaseId <> '' then
      Result := Result + ' databaseId="' + XmlAttribute(DatabaseId) + '"';
    Result := Result + '>' + Body + '</' + Kind + '>';
  finally
    Lines.Free;
  end;
end;

function SqlFolderToMapperXml(const AFolder: string): string;
begin
  var Folder := ExcludeTrailingPathDelimiter(AFolder);
  Result := '<mapper namespace="' + XmlAttribute(ExtractFileName(Folder)) + '">' + #10;
  var Files := TDirectory.GetFiles(Folder, '*.sql');
  TArray.Sort<string>(Files);
  for var SqlFile in Files do
    Result := Result + SqlToMapperStatement(ChangeFileExt(ExtractFileName(SqlFile), ''),
      TFile.ReadAllText(SqlFile, TEncoding.UTF8)) + #10;
  Result := Result + '</mapper>' + #10;
end;

end.
