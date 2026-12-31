/// <summary>
///   DB design wizard — template catalog data structures + JSON parser.
///   Loads data/db-templates.json. ApplyAnswers turns user options into a TImportPlan.
/// </summary>
unit Data.Excel.DbTemplate;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,
  Data.Excel.SchemaInferrer;
{$ENDREGION}

type
  /// <summary>One question of the DB design wizard — a value the user selects or enters.</summary>
  TDBTplQuestion = record
    Id: string;
    Caption: string;
    Kind: string;          // 'yesno' / 'multi' / 'text' / 'number'
    Options: TArray<string>;
    DefaultValue: string;
  end;

  /// <summary>Definition of one table column.</summary>
  TDBTplColumn = record
    Name: string;
    DbType: string;
    NotNull: Boolean;
    PrimaryKey: Boolean;
    AutoIncrement: Boolean;
    Unique: Boolean;
    DefaultValue: string;
    Comment: string;
    FkTable: string;
    FkColumn: string;
  end;

  /// <summary>A rule that adds a column or table when the condition is true.</summary>
  TDBTplConditional = record
    IfExpression: string;       // e.g. "groups=true"
    AddColumnEnabled: Boolean;
    AddColumn: TDBTplColumn;
    AddTable: string;            // name of the new table to add
    AddFK: string;               // adds an FK column to the parent
  end;

  /// <summary>One table of a template — holds columns and conditional rules.</summary>
  TDBTplTable = record
    Name: string;
    Comment: string;
    IfQuestion: string;          // if not empty, a conditional table
    Columns: TArray<TDBTplColumn>;
    Conditional: TArray<TDBTplConditional>;
  end;

  /// <summary>One DB design wizard template — questions and table definitions.</summary>
  TDBTemplate = record
    Id: string;
    Name: string;
    Category: string;
    Icon: string;
    Description: string;
    Keywords: TArray<string>;
    Questions: TArray<TDBTplQuestion>;
    Tables: TArray<TDBTplTable>;
    IsUserDefined: Boolean;     // True: loaded from userdata/db-templates/
    SourceFile: string;         // file path of a user template
  end;

  /// <summary>One template category — ID, name, icon.</summary>
  TDBCategory = record
    Id: string;
    Name: string;
    Icon: string;
  end;

  /// <summary>Template catalog. Reads data/db-templates.json and keeps it.</summary>
  /// <remarks>
  ///   The one instance per process is used through <c>Instance</c>.
  /// </remarks>
  TDBCatalog = class
  strict private
    class var FInstance: TDBCatalog;
    class constructor Create;
    class destructor Destroy;
  private
    FTemplates: TArray<TDBTemplate>;
    FCategories: TArray<TDBCategory>;
    FLoaded: Boolean;
    procedure DoLoad;
    function ParseColumn(AObj: TJsonObject): TDBTplColumn;
    function ParseTable(AObj: TJsonObject): TDBTplTable;
    function ParseTemplate(AObj: TJsonObject): TDBTemplate;
  public
    /// <summary>The one catalog used by the whole process. Created in the class constructor.</summary>
    class property Instance: TDBCatalog read FInstance;
    /// <summary>Reads the templates if they have not been read yet.</summary>
    procedure EnsureLoaded;
    /// <summary>List of all templates. Reads them on the first call.</summary>
    function Templates: TArray<TDBTemplate>;
    /// <summary>List of all categories. Reads them on the first call.</summary>
    function Categories: TArray<TDBCategory>;
    /// <summary>Returns the template with the same Id. Case is ignored; if there is none, an empty record.</summary>
    function FindById(const AId: string): TDBTemplate;
    /// <summary>
    ///   Keyword/name fuzzy matching. Top results in score order.
    /// </summary>
    function &Match(const AQuery: string; AMaxResults: Integer = 5): TArray<TDBTemplate>;
    /// <summary>
    ///   Forced reload (after user templates change).
    /// </summary>
    procedure Reload;
    /// <summary>
    ///   Path of the user template folder.
    /// </summary>
    function UserDir: string;
    /// <summary>
    ///   Saves a new user template (or overwrites an existing ID). True on success.
    /// </summary>
    function SaveUserTemplate(const ATemplate: TDBTemplate): Boolean;
    /// <summary>
    ///   Deletes a user template (deletes the file). System templates are refused.
    /// </summary>
    function DeleteUserTemplate(const AId: string): Boolean;
    /// <summary>
    ///   Imports a template from a JSON file — saved as a user template.
    /// </summary>
    function ImportFromFile(const AFilePath: string;
      out AImportedId: string): Boolean;
    /// <summary>
    ///   Exports the given template to a JSON file.
    /// </summary>
    function ExportToFile(const AId, ADestPath: string): Boolean;
  end;

  /// <summary>
  ///   Template + user answers -> DDL candidates (the TImportPlan of Excel Import).
  /// </summary>
  TDBTemplateApplier = class
  public
    /// <summary>
    ///   AAnswers: { questionId: 'true'/'false'/'text' }.
    /// </summary>
    class function Apply(const ATemplate: TDBTemplate;
      const AAnswers: TDictionary<string, string>;
      const ATargetDialect: string = 'sqlite'): TImportPlan; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.StrUtils,
  System.Generics.Defaults,
  System.AppInfo,
  System.Log,
  System.Utils;
{$ENDREGION}

{ TDBCatalog }

{$REGION 'TDBCatalog'}
class constructor TDBCatalog.Create;
begin
  FInstance := TDBCatalog.Create;
end;

class destructor TDBCatalog.Destroy;
begin
  FreeAndNil(FInstance);
end;

procedure TDBCatalog.EnsureLoaded;
begin
  if not FLoaded then
  begin
    DoLoad;
  end;

end;

function TDBCatalog.ParseColumn(AObj: TJsonObject): TDBTplColumn;
begin
  Result := Default(TDBTplColumn);
  Result.Name := AObj.S['name'];
  Result.DbType := AObj.S['type'];
  if AObj.Contains('notnull') then
  begin
    Result.NotNull := AObj.B['notnull'];
  end;

  if AObj.Contains('pk') then
  begin
    Result.PrimaryKey := AObj.B['pk'];
  end;

  if AObj.Contains('autoinc') then
  begin
    Result.AutoIncrement := AObj.B['autoinc'];
  end;

  if AObj.Contains('unique') then
  begin
    Result.Unique := AObj.B['unique'];
  end;

  if AObj.Contains('default') then
  begin
    Result.DefaultValue := AObj.S['default'];
  end;

  if AObj.Contains('comment') then
  begin
    Result.Comment := AObj.S['comment'];
  end;

  if AObj.Contains('fkTable') then
  begin
    Result.FkTable := AObj.S['fkTable'];
  end;

  if AObj.Contains('fkColumn') then
  begin
    Result.FkColumn := AObj.S['fkColumn'];
  end;

end;

function TDBCatalog.ParseTable(AObj: TJsonObject): TDBTplTable;
begin
  Result := Default(TDBTplTable);
  Result.Name := AObj.S['name'];
  if AObj.Contains('comment') then
  begin
    Result.Comment := AObj.S['comment'];
  end;

  if AObj.Contains('ifQuestion') then
  begin
    Result.IfQuestion := AObj.S['ifQuestion'];
  end;

  if AObj.Contains('columns') then
  begin
    var LArr := AObj.A['columns'];
    SetLength(Result.Columns, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      Result.Columns[I] := ParseColumn(LArr.O[I]);
  end;
  if AObj.Contains('conditional') then
  begin
    var LArr := AObj.A['conditional'];
    SetLength(Result.Conditional, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
    begin
      var LCObj := LArr.O[I];
      Result.Conditional[I] := Default(TDBTplConditional);
      Result.Conditional[I].IfExpression := LCObj.S['if'];
      if LCObj.Contains('addColumn') then
      begin
        Result.Conditional[I].AddColumnEnabled := True;
        Result.Conditional[I].AddColumn := ParseColumn(LCObj.O['addColumn']);
      end;
      if LCObj.Contains('addTable') then
      begin
        Result.Conditional[I].AddTable := LCObj.S['addTable'];
      end;

      if LCObj.Contains('addFK') then
      begin
        Result.Conditional[I].AddFK := LCObj.S['addFK'];
      end;

    end;
  end;
end;

function TDBCatalog.ParseTemplate(AObj: TJsonObject): TDBTemplate;
begin
  Result := Default(TDBTemplate);
  Result.Id := AObj.S['id'];
  Result.Name := AObj.S['name'];
  Result.Category := AObj.S['category'];
  Result.Icon := AObj.S['icon'];
  Result.Description := AObj.S['description'];
  if AObj.Contains('keywords') then
  begin
    var LArr := AObj.A['keywords'];
    SetLength(Result.Keywords, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      Result.Keywords[I] := LArr.S[I];
  end;
  if AObj.Contains('questions') then
  begin
    var LArr := AObj.A['questions'];
    SetLength(Result.Questions, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
    begin
      var LQ := LArr.O[I];
      Result.Questions[I].Id := LQ.S['id'];
      Result.Questions[I].Caption := LQ.S['caption'];
      Result.Questions[I].Kind := LQ.S['kind'];
      if LQ.Contains('default') then
      begin
        Result.Questions[I].DefaultValue := LQ.S['default'];
      end;

      if LQ.Contains('options') then
      begin
        var LOpts := LQ.A['options'];
        SetLength(Result.Questions[I].Options, LOpts.Count);
        for var K := 0 to LOpts.Count - 1 do
          Result.Questions[I].Options[K] := LOpts.S[K];
      end;
    end;
  end;
  if AObj.Contains('tables') then
  begin
    var LArr := AObj.A['tables'];
    SetLength(Result.Tables, LArr.Count);
    for var I := 0 to LArr.Count - 1 do
      Result.Tables[I] := ParseTable(LArr.O[I]);
  end;
end;

procedure TDBCatalog.DoLoad;
var
  LPath: string;
  LRoot, LObj: TJsonObject;
  LArr: TJsonArray;
  LList: TList<TDBTemplate>;
begin
  FLoaded := True;
  SetLength(FTemplates, 0);
  SetLength(FCategories, 0);
  LList := TList<TDBTemplate>.Create;
  try
    { 1) 시스템 카탈로그 (data/db-templates.json) }
    LPath := TPath.Combine(TAppInfo.Paths.Resources, 'db-templates.json');
    if TFile.Exists(LPath) then
    begin
      try
        LRoot := TJsonObject.Parse(TFile.ReadAllText(LPath, TEncoding.UTF8))
          as TJsonObject;
      except LRoot := nil; end;
      if LRoot <> nil then
      try
        if LRoot.Contains('categories') then
        begin
          LArr := LRoot.A['categories'];
          SetLength(FCategories, LArr.Count);
          for var I := 0 to LArr.Count - 1 do
          begin
            LObj := LArr.O[I];
            FCategories[I].Id := LObj.S['id'];
            FCategories[I].Name := LObj.S['name'];
            FCategories[I].Icon := LObj.S['icon'];
          end;
        end;
        if LRoot.Contains('templates') then
        begin
          LArr := LRoot.A['templates'];
          for var I := 0 to LArr.Count - 1 do
            LList.Add(ParseTemplate(LArr.O[I]));
        end;
      finally
        LRoot.Free;
      end;
    end;

    { 2) 사용자 카탈로그 (userdata/db-templates/*.json) — 각 파일이 하나의 템플릿 }
    var LUserDir := UserDir;
    if TDirectory.Exists(LUserDir) then
    begin
      var LFiles := TDirectory.GetFiles(LUserDir, '*.json');
      for var LFile in LFiles do
      begin
        try
          LRoot := TJsonObject.Parse(TFile.ReadAllText(LFile, TEncoding.UTF8))
            as TJsonObject;
        except Continue; end;
        try
          { 파싱 자체를 파일별로 보호 — 손상된 사용자 템플릿 1개가 전체 카탈로그
            로드를 중단시키지 않도록 한다. }
          try
            var LTpl := ParseTemplate(LRoot);
            LTpl.IsUserDefined := True;
            LTpl.SourceFile := LFile;
            { 카테고리 미정 시 'user' 로 강제 }
            if LTpl.Category = '' then
            begin
              LTpl.Category := 'user';
            end;

            LList.Add(LTpl);
          except
            on E: Exception do
              ODS('[DbTemplate] parse failed (%s): %s', [LFile, E.Message]);
          end;
        finally
          LRoot.Free;
        end;
      end;
    end;

    { 사용자 카테고리 자동 추가 }
    if Length(FCategories) > 0 then
    begin
      var LHasUser := False;
      for var C in FCategories do
        if C.Id = 'user' then begin LHasUser := True; Break; end;
      if not LHasUser then
      begin
        SetLength(FCategories, Length(FCategories) + 1);
        FCategories[High(FCategories)].Id := 'user';
        FCategories[High(FCategories)].Name := '내 템플릿';
        FCategories[High(FCategories)].Icon := '⭐';
      end;
    end;

    FTemplates := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TDBCatalog.UserDir: string;
begin
  Result := TPath.Combine(TAppInfo.Paths.Data, 'db-templates');
end;

function TDBCatalog.SaveUserTemplate(const ATemplate: TDBTemplate): Boolean;
var
  LRoot, LTblObj, LColObj, LQObj: TJsonObject;
  LTblArr, LColArr, LQArr, LKwArr: TJsonArray;
  LDir, LPath: string;
begin
  Result := False;
  if (ATemplate.Id = '') or (ATemplate.Name = '') then
  begin
    Exit;
  end;

  LDir := UserDir;
  if not TDirectory.Exists(LDir) then
  begin
    TDirectory.CreateDirectory(LDir);
  end;

  LRoot := TJsonObject.Create;
  try
    LRoot.S['id'] := ATemplate.Id;
    LRoot.S['name'] := ATemplate.Name;
    LRoot.S['category'] := System.StrUtils.IfThen(ATemplate.Category <> '', ATemplate.Category, 'user');
    LRoot.S['icon'] := System.StrUtils.IfThen(ATemplate.Icon <> '', ATemplate.Icon, '⭐');
    LRoot.S['description'] := ATemplate.Description;
    LKwArr := LRoot.A['keywords'];
    for var K in ATemplate.Keywords do
    begin
      LKwArr.Add(K);
    end;

    LQArr := LRoot.A['questions'];
    for var Q in ATemplate.Questions do
    begin
      LQObj := LQArr.AddObject;
      LQObj.S['id'] := Q.Id;
      LQObj.S['caption'] := Q.Caption;
      LQObj.S['kind'] := Q.Kind;
      if Q.DefaultValue <> '' then
      begin
        LQObj.S['default'] := Q.DefaultValue;
      end;

      if Length(Q.Options) > 0 then
      begin
        var LOA := LQObj.A['options'];
        for var O in Q.Options do
        begin
          LOA.Add(O);
        end;

      end;
    end;

    LTblArr := LRoot.A['tables'];
    for var T in ATemplate.Tables do
    begin
      LTblObj := LTblArr.AddObject;
      LTblObj.S['name'] := T.Name;
      if T.Comment <> '' then
      begin
        LTblObj.S['comment'] := T.Comment;
      end;

      LColArr := LTblObj.A['columns'];
      for var C in T.Columns do
      begin
        LColObj := LColArr.AddObject;
        LColObj.S['name'] := C.Name;
        LColObj.S['type'] := C.DbType;
        if C.NotNull then
        begin
          LColObj.B['notnull'] := True;
        end;

        if C.PrimaryKey then
        begin
          LColObj.B['pk'] := True;
        end;

        if C.AutoIncrement then
        begin
          LColObj.B['autoinc'] := True;
        end;

        if C.Unique then
        begin
          LColObj.B['unique'] := True;
        end;

        if C.DefaultValue <> '' then
        begin
          LColObj.S['default'] := C.DefaultValue;
        end;

        if C.Comment <> '' then
        begin
          LColObj.S['comment'] := C.Comment;
        end;

        if C.FkTable <> '' then
        begin
          LColObj.S['fkTable'] := C.FkTable;
          LColObj.S['fkColumn'] := C.FkColumn;
        end;
      end;
    end;

    LPath := TPath.Combine(LDir, ATemplate.Id + '.json');
    TFile.WriteAllText(LPath, LRoot.ToJSON(False), TEncoding.UTF8);
    Result := True;
  finally
    LRoot.Free;
  end;
end;

function TDBCatalog.DeleteUserTemplate(const AId: string): Boolean;
var
  LPath: string;
begin
  Result := False;
  EnsureLoaded;
  for var T in FTemplates do
  begin
    if SameText(T.Id, AId) and T.IsUserDefined and (T.SourceFile <> '') then
    begin
      LPath := T.SourceFile;
      try
        TFile.Delete(LPath);
        Result := True;
        Reload;
      except
        on E: Exception do
        begin
          { 주의: 삭제 실패는 Result=False 로만 드러나 "지워진 것처럼" 보이기 쉽다 —
            파일이 잠겨 있었는지 권한 문제인지 알 수 있게 남긴다. }
          TLog.Instance.Error(Format('사용자 템플릿 삭제 실패: %s (%s: %s)',
            [LPath, E.ClassName, E.Message]), 'Excel');
        end;
      end;

      Exit;
    end;
  end;
end;

function TDBCatalog.ImportFromFile(const AFilePath: string;
  out AImportedId: string): Boolean;
var
  LRoot: TJsonObject;
  LTpl: TDBTemplate;
begin
  Result := False;
  AImportedId := '';
  if not TFile.Exists(AFilePath) then
  begin
    Exit;
  end;

  try
    LRoot := TJsonObject.Parse(TFile.ReadAllText(AFilePath, TEncoding.UTF8))
      as TJsonObject;
  except Exit; end;
  try
    LTpl := ParseTemplate(LRoot);
    if LTpl.Id = '' then
    begin
      Exit;
    end;

    { 충돌 회피 — 같은 ID 가 시스템 템플릿이면 user_ prefix 부여 }
    EnsureLoaded;
    for var T in FTemplates do
      if SameText(T.Id, LTpl.Id) and not T.IsUserDefined then
      begin
        LTpl.Id := 'user_' + LTpl.Id;
        Break;
      end;
    AImportedId := LTpl.Id;
    Result := SaveUserTemplate(LTpl);
    if Result then
    begin
      Reload;
    end;

  finally
    LRoot.Free;
  end;
end;

function TDBCatalog.ExportToFile(const AId, ADestPath: string): Boolean;
var
  LTpl: TDBTemplate;
begin
  Result := False;
  LTpl := FindById(AId);

  if LTpl.Id = '' then
  begin
    Exit;
  end;

  { 임시 user 템플릿으로 저장 후 ADestPath 로 복사 — 같은 직렬화 사용.
    LTpl 은 값 복사본이라 Id 를 바꿔도 원본 목록은 그대로다(되돌릴 필요 없음). }
  LTpl.Id := '__export_temp__';

  if not SaveUserTemplate(LTpl) then
  begin
    Exit;
  end;

  try
    var LSrc := TPath.Combine(UserDir, '__export_temp__.json');
    if TFile.Exists(LSrc) then
    begin
      TFile.Copy(LSrc, ADestPath, True);
      TFile.Delete(LSrc);
      Result := True;
    end;
  except
    on E: Exception do
    begin
      { 주의: 내보내기 실패가 Result=False 로만 드러난다 — 대상 경로 권한인지 원본 문제인지
        구분할 수 있게 남긴다. }
      TLog.Instance.Error(Format('템플릿 내보내기 실패: %s -> %s (%s: %s)',
        [AId, ADestPath, E.ClassName, E.Message]), 'Excel');
    end;
  end;
end;

procedure TDBCatalog.Reload;
begin
  FLoaded := False;
  DoLoad;
end;

function TDBCatalog.Templates: TArray<TDBTemplate>;
begin
  EnsureLoaded;
  Result := FTemplates;
end;

function TDBCatalog.Categories: TArray<TDBCategory>;
begin
  EnsureLoaded;
  Result := FCategories;
end;

function TDBCatalog.FindById(const AId: string): TDBTemplate;
begin
  EnsureLoaded;
  for var T in FTemplates do
    if SameText(T.Id, AId) then
    begin
      Exit(T);
    end;

  Result := Default(TDBTemplate);
end;

type
  TScorePair = record
    Score: Integer;
    Idx: Integer;
  end;

function TDBCatalog.Match(const AQuery: string;
  AMaxResults: Integer): TArray<TDBTemplate>;
var
  LScores: TList<TScorePair>;
  LPair: TScorePair;
  LQ: string;
  LScore: Integer;
  LCount: Integer;
begin
  EnsureLoaded;
  LQ := AQuery.Trim.ToLower;
  if LQ = '' then
  begin
    Result := FTemplates;
    Exit;
  end;

  LScores := TList<TScorePair>.Create;
  try
    for var I := 0 to High(FTemplates) do
    begin
      LScore := 0;
      var T := FTemplates[I];
      if LQ = T.Name.ToLower then
      begin
        Inc(LScore, 100);
      end;

      if T.Name.ToLower.Contains(LQ) then
      begin
        Inc(LScore, 30);
      end;

      if T.Description.ToLower.Contains(LQ) then
      begin
        Inc(LScore, 10);
      end;

      for var K in T.Keywords do
        if K.ToLower.Contains(LQ) or LQ.Contains(K.ToLower) then
          Inc(LScore, 20);
      if LScore > 0 then
      begin
        LPair.Score := LScore;
        LPair.Idx := I;
        LScores.Add(LPair);
      end;
    end;
    LScores.Sort(TComparer<TScorePair>.Construct(
      function(const A, B: TScorePair): Integer
      begin
        Result := B.Score - A.Score;
      end));
    LCount := LScores.Count;
    if LCount > AMaxResults then
    begin
      LCount := AMaxResults;
    end;

    SetLength(Result, LCount);
    for var J := 0 to LCount - 1 do
      Result[J] := FTemplates[LScores[J].Idx];
  finally
    LScores.Free;
  end;
end;

{ TDBTemplateApplier }

{$ENDREGION}

{$REGION 'TDBTemplateApplier'}
class function TDBTemplateApplier.Apply(const ATemplate: TDBTemplate;
  const AAnswers: TDictionary<string, string>;
  const ATargetDialect: string): TImportPlan;

  function EvalCondition(const AExpr: string): Boolean;
  var
    LParts: TArray<string>;
    LVal: string;
  begin
    Result := False;
    LParts := AExpr.Split(['=']);
    if Length(LParts) <> 2 then
    begin
      Exit;
    end;

    if AAnswers.TryGetValue(LParts[0].Trim, LVal) then
      Result := SameText(LVal.Trim, LParts[1].Trim);
  end;

  function ToInferredColumn(const AC: TDBTplColumn): TInferredColumn;
  begin
    Result := Default(TInferredColumn);
    Result.Name := AC.Name;
    Result.OriginalHeader := AC.Comment;
    Result.DbType := AC.DbType;
    Result.IsNullable := not AC.NotNull;
    Result.IsPrimaryKey := AC.PrimaryKey;
    Result.IsAutoIncrement := AC.AutoIncrement;
    Result.IsUnique := AC.Unique;
    if AC.FkTable <> '' then
    begin
      Result.ForeignKey.Enabled := True;
      Result.ForeignKey.Table := AC.FkTable;
      Result.ForeignKey.Column := AC.FkColumn;
      Result.ForeignKey.Confidence := 1.0;
    end;
  end;

var
  LTbl: TInferredTable;
  LTables: TList<TInferredTable>;
begin
  Result := Default(TImportPlan);
  Result.TargetDialect := ATargetDialect;

  LTables := TList<TInferredTable>.Create;
  try
    for var T in ATemplate.Tables do
    begin
      { 조건부 테이블 — IfQuestion 평가 }
      if (T.IfQuestion <> '') and not EvalCondition(T.IfQuestion) then
      begin
        Continue;
      end;

      LTbl := Default(TInferredTable);
      LTbl.Name := T.Name;
      LTbl.OriginalSheetName := T.Name;
      LTbl.Comment := T.Comment;
      LTbl.RowCount := 0;  // 새 테이블 — 데이터 없음
      LTbl.HeaderRow := 0;

      var LCols: TList<TInferredColumn>;
      LCols := TList<TInferredColumn>.Create;
      try
        for var C in T.Columns do
          LCols.Add(ToInferredColumn(C));
        { 조건부 컬럼 추가 }
        for var Cond in T.Conditional do
        begin
          if not EvalCondition(Cond.IfExpression) then
          begin
            Continue;
          end;

          if Cond.AddColumnEnabled then
            LCols.Add(ToInferredColumn(Cond.AddColumn));
          if Cond.AddFK <> '' then
          begin
            var LFkCol := Default(TInferredColumn);
            LFkCol.Name := Cond.AddFK;
            LFkCol.DbType := 'INTEGER';
            LFkCol.IsNullable := True;
            LFkCol.ForeignKey.Enabled := True;
            LFkCol.ForeignKey.Table := Cond.AddTable;
            LFkCol.ForeignKey.Column := 'id';
            LFkCol.ForeignKey.Confidence := 1.0;
            LCols.Add(LFkCol);
          end;
        end;
        LTbl.Columns := LCols.ToArray;
      finally
        LCols.Free;
      end;
      LTables.Add(LTbl);
    end;
    Result.Tables := LTables.ToArray;
  finally
    LTables.Free;
  end;
end;

{$ENDREGION}

end.
