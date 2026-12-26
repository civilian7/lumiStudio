/// <summary>
///   현재 DB 의 스키마를 TDbTemplate 으로 추출 — Phase 4 사용자 정의 템플릿용.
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
  /// <summary>활성 DB 스키마를 <c>TDbTemplate</c> 으로 바꾸는 도우미. 클래스 메서드로만 쓴다.</summary>
  TDbSchemaExtractor = class
  public
    /// <summary>
    ///   활성 DB → TDbTemplate 변환. 사용자가 이름/설명 수정 가능하도록
    ///   기본값만 채움.
    /// </summary>
    /// <remarks>서버의 시스템 뷰(sys, INFORMATION_SCHEMA)는 뺀다. 여러 스키마에 있는 이름은 <c>스키마_이름</c> 이 된다.</remarks>
    class function Extract(AProvider: IDatabaseProvider;
      const ATemplateName, ADescription: string): TDbTemplate; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils;
{$ENDREGION}

{ TDbSchemaExtractor }

{$REGION 'TDbSchemaExtractor'}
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

class function TDbSchemaExtractor.Extract(AProvider: IDatabaseProvider;
  const ATemplateName, ADescription: string): TDbTemplate;
var
  LTables: TArray<TNavTableInfo>;
  LCols: TArray<TNavColumnInfo>;
  LTblList: TList<TDbTplTable>;
  LColList: TList<TDbTplColumn>;
  LTbl: TDbTplTable;
  LCol: TDbTplColumn;
  LSafeId: string;
begin
  Result := Default(TDbTemplate);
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

  LTblList := TList<TDbTplTable>.Create;
  try
    LTables := AProvider.GetTables;
    for var TInfo in LTables do
    begin
      if IsSystemSchema(TInfo.SchemaName) then
        Continue;

      LTbl := Default(TDbTplTable);
      LTbl.Name := TInfo.Name;
      if (TInfo.SchemaName <> '') and IsRepeated(LTables, TInfo.Name) then
        LTbl.Name := TInfo.SchemaName + '_' + TInfo.Name;

      LColList := TList<TDbTplColumn>.Create;
      try
        LCols := AProvider.GetColumns(TDbProviderHelper.TableReference(TInfo));
        for var CInfo in LCols do
        begin
          LCol := Default(TDbTplColumn);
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
