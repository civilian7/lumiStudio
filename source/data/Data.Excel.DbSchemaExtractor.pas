/// <summary>
///   Extracts the schema of the current DB as a TDBTemplate — for Phase 4 user-defined templates.
/// </summary>
unit Data.Excel.DbSchemaExtractor;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Excel.DbTemplate;
{$ENDREGION}

type
  /// <summary>Helper that turns the active DB schema into a <c>TDBTemplate</c>. Used through class methods only.</summary>
  TDBSchemaExtractor = class
  public
    /// <summary>
    ///   Converts the active DB to a TDBTemplate. Fills in only default values so that
    ///   the user can edit the name and description.
    /// </summary>
    /// <remarks>Excludes the server's system views (sys, INFORMATION_SCHEMA). A name that exists in several
    /// schemas becomes <c>schema_name</c>.</remarks>
    class function Extract(AProvider: IDatabaseProvider;
      const ATemplateName, ADescription: string): TDBTemplate; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils;
{$ENDREGION}

{ TDBSchemaExtractor }

{$REGION 'TDBSchemaExtractor'}
function IsSystemSchema(const ASchema: string): Boolean;
begin
  Result := SameText(ASchema, 'sys') or SameText(ASchema, 'INFORMATION_SCHEMA');
end;

{ whether more than one schema has a table of this name }
function IsRepeated(const ATables: TArray<TNavTableInfo>; const AName: string): Boolean;
begin
  var Count := 0;
  for var Table in ATables do
    if SameText(Table.Name, AName) and not IsSystemSchema(Table.SchemaName) then
      Inc(Count);
  Result := Count > 1;
end;

class function TDBSchemaExtractor.Extract(AProvider: IDatabaseProvider;
  const ATemplateName, ADescription: string): TDBTemplate;
var
  LTables: TArray<TNavTableInfo>;
  LCols: TArray<TNavColumnInfo>;
  LTblList: TList<TDBTplTable>;
  LColList: TList<TDBTplColumn>;
  LTbl: TDBTplTable;
  LCol: TDBTplColumn;
  LSafeId: string;
begin
  Result := Default(TDBTemplate);
  if AProvider = nil then
  begin
    Exit;
  end;

  { ID 생성 — 이름을 lowercase + underscore }
  LSafeId := 'user_';
  for var I := 1 to Length(ATemplateName) do
  begin
    var C := ATemplateName[I];
    case C of
      'A'..'Z': LSafeId := LSafeId + Char(Ord(C) + 32);
      'a'..'z', '0'..'9', '_': LSafeId := LSafeId + C;
      ' ', '-': LSafeId := LSafeId + '_';
    end;
  end;
  if LSafeId = 'user_' then
    LSafeId := 'user_' + FormatDateTime('yyyymmddhhnnss', Now);

  Result.Id := LSafeId;
  Result.Name := ATemplateName;
  Result.Category := 'user';
  Result.Icon := '⭐';
  Result.Description := ADescription;

  LTblList := TList<TDBTplTable>.Create;
  try
    LTables := AProvider.GetTables;
    for var TInfo in LTables do
    begin
      if IsSystemSchema(TInfo.SchemaName) then
        Continue;

      LTbl := Default(TDBTplTable);
      LTbl.Name := TInfo.Name;
      if (TInfo.SchemaName <> '') and IsRepeated(LTables, TInfo.Name) then
        LTbl.Name := TInfo.SchemaName + '_' + TInfo.Name;

      LColList := TList<TDBTplColumn>.Create;
      try
        LCols := AProvider.GetColumns(TDBProviderHelper.TableReference(TInfo));
        for var CInfo in LCols do
        begin
          LCol := Default(TDBTplColumn);
          LCol.Name := CInfo.Name;
          LCol.DbType := UpperCase(CInfo.ColType);
          { 표준 타입으로 정규화 }
          if LCol.DbType.StartsWith('VARCHAR') or LCol.DbType.StartsWith('CHAR') or
             LCol.DbType.StartsWith('NVARCHAR') or LCol.DbType.StartsWith('NCHAR') then
            LCol.DbType := 'TEXT'
          else if LCol.DbType.StartsWith('NUMERIC') or LCol.DbType.StartsWith('DECIMAL') or
                  LCol.DbType.StartsWith('FLOAT') or LCol.DbType.StartsWith('DOUBLE') then
            LCol.DbType := 'REAL'
          else if LCol.DbType.StartsWith('INT') or LCol.DbType.StartsWith('BIGINT') or
                  LCol.DbType.StartsWith('SMALLINT') or LCol.DbType.StartsWith('TINYINT') then
            LCol.DbType := 'INTEGER'
          else
          if LCol.DbType.StartsWith('TIMESTAMP') or LCol.DbType.StartsWith('DATETIME') then
            LCol.DbType := 'DATE'
          else
          if LCol.DbType.StartsWith('BOOL') or (LCol.DbType = 'BIT') then
            LCol.DbType := 'BOOLEAN';
          if LCol.DbType = '' then
          begin
            LCol.DbType := 'TEXT';
          end;

          LCol.NotNull := CInfo.NotNull;
          LCol.PrimaryKey := CInfo.PK > 0;
          LCol.AutoIncrement := CInfo.AutoIncrement;
          LCol.DefaultValue := CInfo.DefaultValue;
          if CInfo.FKTable <> '' then
          begin
            LCol.FkTable := CInfo.FKTable;
            LCol.FkColumn := CInfo.FKColumn;
          end;
          LColList.Add(LCol);
        end;
        LTbl.Columns := LColList.ToArray;
      finally
        LColList.Free;
      end;

      LTblList.Add(LTbl);
    end;
    Result.Tables := LTblList.ToArray;
  finally
    LTblList.Free;
  end;
end;

{$ENDREGION}

end.
