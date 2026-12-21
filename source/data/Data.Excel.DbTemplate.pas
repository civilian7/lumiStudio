/// <summary>
///   DB 설계 마법사 — 템플릿 카탈로그 자료구조 + JSON 파서.
///   data/db-templates.json 로드. ApplyAnswers 로 사용자 옵션 → TImportPlan.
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
  /// <summary>DB 설계 마법사 질문 하나 — 사용자가 고르거나 입력하는 값.</summary>
  TDbTplQuestion = record
    Id: string;
    Caption: string;
    Kind: string;          // 'yesno' / 'multi' / 'text' / 'number'
    Options: TArray<string>;
    DefaultValue: string;
  end;

  /// <summary>테이블 컬럼 하나의 정의.</summary>
  TDbTplColumn = record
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

  /// <summary>조건이 참일 때 컬럼이나 테이블을 더하는 규칙.</summary>
  TDbTplConditional = record
    IfExpression: string;       // 예: "groups=true"
    AddColumnEnabled: Boolean;
    AddColumn: TDbTplColumn;
    AddTable: string;            // 새 테이블 추가하라는 이름
    AddFK: string;               // 부모에 FK 컬럼 추가
  end;

  /// <summary>템플릿에 속한 테이블 하나 — 컬럼과 조건부 규칙을 담는다.</summary>
  TDbTplTable = record
    Name: string;
    Comment: string;
    IfQuestion: string;          // 비어있지 않으면 조건부 테이블
    Columns: TArray<TDbTplColumn>;
    Conditional: TArray<TDbTplConditional>;
  end;

  /// <summary>DB 설계 마법사 템플릿 하나 — 질문과 테이블 정의.</summary>
  TDbTemplate = record
    Id: string;
    Name: string;
    Category: string;
    Icon: string;
    Description: string;
    Keywords: TArray<string>;
    Questions: TArray<TDbTplQuestion>;
    Tables: TArray<TDbTplTable>;
    IsUserDefined: Boolean;     // True: userdata/db-templates/ 에서 로드
    SourceFile: string;         // 사용자 템플릿의 파일 경로
  end;

  /// <summary>템플릿 분류 하나 — ID·이름·아이콘.</summary>
  TDbCategory = record
    Id: string;
    Name: string;
    Icon: string;
  end;

  /// <summary>템플릿 카탈로그. data/db-templates.json 을 읽어 보관한다.</summary>
  /// <remarks>
  ///   프로세스에 하나뿐인 인스턴스는 <c>Instance</c> 로 쓴다.
  /// </remarks>
  TDbCatalog = class
  strict private
    class var FInstance: TDbCatalog;
    class constructor Create;
    class destructor Destroy;
  private
    FTemplates: TArray<TDbTemplate>;
    FCategories: TArray<TDbCategory>;
    FLoaded: Boolean;
    procedure DoLoad;
    function ParseColumn(AObj: TJsonObject): TDbTplColumn;
    function ParseTable(AObj: TJsonObject): TDbTplTable;
    function ParseTemplate(AObj: TJsonObject): TDbTemplate;
  public
    /// <summary>프로세스 전체에서 쓰는 카탈로그 하나. 클래스 생성자에서 만든다.</summary>
    class property Instance: TDbCatalog read FInstance;
    /// <summary>아직 읽지 않았으면 템플릿을 읽는다.</summary>
    procedure EnsureLoaded;
    /// <summary>전체 템플릿 목록. 처음 부르면 읽는다.</summary>
    function Templates: TArray<TDbTemplate>;
    /// <summary>전체 분류 목록. 처음 부르면 읽는다.</summary>
    function Categories: TArray<TDbCategory>;
    /// <summary>Id 가 같은 템플릿을 돌려준다. 대소문자는 무시하며, 없으면 빈 레코드다.</summary>
    function FindById(const AId: string): TDbTemplate;
    /// <summary>
    ///   키워드/이름 fuzzy 매칭. 점수순 상위 결과.
    /// </summary>
    function &Match(const AQuery: string; AMaxResults: Integer = 5): TArray<TDbTemplate>;
    /// <summary>
    ///   강제 재로드 (사용자 템플릿 변경 후).
    /// </summary>
    procedure Reload;
    /// <summary>
    ///   사용자 템플릿 폴더 경로.
    /// </summary>
    function UserDir: string;
    /// <summary>
    ///   새 사용자 템플릿 저장 (또는 기존 ID 덮어쓰기). True 시 성공.
    /// </summary>
    function SaveUserTemplate(const ATemplate: TDbTemplate): Boolean;
    /// <summary>
    ///   사용자 템플릿 삭제 (파일 삭제). 시스템 템플릿은 거부.
    /// </summary>
    function DeleteUserTemplate(const AId: string): Boolean;
    /// <summary>
    ///   JSON 파일에서 템플릿 import — 사용자 템플릿으로 저장.
    /// </summary>
    function ImportFromFile(const AFilePath: string;
      out AImportedId: string): Boolean;
    /// <summary>
    ///   지정 템플릿을 JSON 파일로 export.
    /// </summary>
    function ExportToFile(const AId, ADestPath: string): Boolean;
  end;

  /// <summary>
  ///   템플릿 + 사용자 답변 → DDL 후보 (Excel Import 의 TImportPlan).
  /// </summary>
  TDbTemplateApplier = class
  public
    /// <summary>
    ///   AAnswers: { questionId: 'true'/'false'/'text' }.
    /// </summary>
    class function Apply(const ATemplate: TDbTemplate;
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

{ TDbCatalog }

{$REGION 'TDbCatalog'}
class constructor TDbCatalog.Create;
begin
  FInstance := TDbCatalog.Create;
end;

class destructor TDbCatalog.Destroy;
begin
  FreeAndNil(FInstance);
end;

procedure TDbCatalog.EnsureLoaded;
begin
  if not FLoaded then
  begin
    DoLoad;
  end;

end;

function TDbCatalog.ParseColumn(AObj: TJsonObject): TDbTplColumn;
begin
  Result := Default(TDbTplColumn);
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

function TDbCatalog.ParseTable(AObj: TJsonObject): TDbTplTable;
begin
  Result := Default(TDbTplTable);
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
      Result.Conditional[I] := Default(TDbTplConditional);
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

function TDbCatalog.ParseTemplate(AObj: TJsonObject): TDbTemplate;
begin
  Result := Default(TDbTemplate);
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

procedure TDbCatalog.DoLoad;
var
  LPath: string;
  LRoot, LObj: TJsonObject;
  LArr: TJsonArray;
  LList: TList<TDbTemplate>;
begin
  FLoaded := True;
  SetLength(FTemplates, 0);
  SetLength(FCategories, 0);
  LList := TList<TDbTemplate>.Create;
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

function TDbCatalog.UserDir: string;
begin
  Result := TPath.Combine(TAppInfo.Paths.Data, 'db-templates');
end;

function TDbCatalog.SaveUserTemplate(const ATemplate: TDbTemplate): Boolean;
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

function TDbCatalog.DeleteUserTemplate(const AId: string): Boolean;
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

function TDbCatalog.ImportFromFile(const AFilePath: string;
  out AImportedId: string): Boolean;
var
  LRoot: TJsonObject;
  LTpl: TDbTemplate;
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

function TDbCatalog.ExportToFile(const AId, ADestPath: string): Boolean;
var
  LTpl: TDbTemplate;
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

procedure TDbCatalog.Reload;
begin
  FLoaded := False;
  DoLoad;
end;

function TDbCatalog.Templates: TArray<TDbTemplate>;
begin
  EnsureLoaded;
  Result := FTemplates;
end;

function TDbCatalog.Categories: TArray<TDbCategory>;
begin
  EnsureLoaded;
  Result := FCategories;
end;

function TDbCatalog.FindById(const AId: string): TDbTemplate;
begin
  EnsureLoaded;
  for var T in FTemplates do
    if SameText(T.Id, AId) then
    begin
      Exit(T);
    end;

  Result := Default(TDbTemplate);
end;

type
  TScorePair = record
    Score: Integer;
    Idx: Integer;
  end;

function TDbCatalog.Match(const AQuery: string;
  AMaxResults: Integer): TArray<TDbTemplate>;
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

{ TDbTemplateApplier }

{$ENDREGION}

{$REGION 'TDbTemplateApplier'}
class function TDbTemplateApplier.Apply(const ATemplate: TDbTemplate;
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

  function ToInferredColumn(const AC: TDbTplColumn): TInferredColumn;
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
