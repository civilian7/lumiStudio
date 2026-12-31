/// <summary>
///   lumisqlite common types and records for Delphi wrapper
/// </summary>
unit Data.Sql.SQLite.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   Table/View info from LumiSqlite_GetTables
  /// </summary>
  TTableInfo = record
    Name: string;
    TableType: string;  // 'table' or 'view'
  end;

  TTableInfoArray = TArray<TTableInfo>;

  /// <summary>
  ///   Column info from LumiSqlite_GetColumns
  /// </summary>
  TColumnInfo = record
    Name: string;
    ColType: string;
    NotNull: Boolean;
    PK: Integer;
    DefaultValue: string;
    Generated: Integer;  // 0=normal, 2=STORED, 3=VIRTUAL
    HasDefault: Boolean;
  end;

  TColumnInfoArray = TArray<TColumnInfo>;

  /// <summary>
  ///   Index info from LumiSqlite_GetIndexes
  /// </summary>
  TIndexInfo = record
    Name: string;
    IsUnique: Boolean;
    IsPartial: Boolean;
    Columns: TArray<string>;
  end;

  TIndexInfoArray = TArray<TIndexInfo>;

  /// <summary>
  ///   Foreign key info from LumiSqlite_GetForeignKeys
  /// </summary>
  TForeignKeyInfo = record
    FromColumn: string;
    ToTable: string;
    ToColumn: string;
    OnUpdate: string;
    OnDelete: string;
  end;

  TForeignKeyInfoArray = TArray<TForeignKeyInfo>;

  /// <summary>
  ///   Trigger info from LumiSqlite_GetTriggers
  /// </summary>
  TTriggerInfo = record
    Name: string;
    SQL: string;
  end;

  TTriggerInfoArray = TArray<TTriggerInfo>;

  /// <summary>
  ///   Database info from LumiSqlite_GetDBInfo
  /// </summary>
  TDBInfo = record
    PageSize: Int64;
    PageCount: Int64;
    FreelistCount: Int64;
    FileSize: Int64;
  end;

  /// <summary>
  ///   Unified column detail information (for the Structure tab)
  /// </summary>
  TColumnDetail = record
    Cid: Integer;
    Name: string;
    ColType: string;
    PK: Integer;
    NotNull: Boolean;
    IsUnique: Boolean;
    DefaultValue: string;
    HasDefault: Boolean;
    FKTable: string;
    FKColumn: string;
    FKOnUpdate: string;
    FKOnDelete: string;
    CheckExpr: string;
    Collation: string;
    Generated: Integer;  // 0=normal, 2=stored, 3=virtual
  end;

  TColumnDetailArray = TArray<TColumnDetail>;

  /// <summary>
  ///   Unified table detail information (for the Structure tab)
  /// </summary>
  TTableDetail = record
    Name: string;
    WithoutRowId: Boolean;
    IsStrict: Boolean;
    Columns: TColumnDetailArray;
    TableChecks: TArray<string>;
  end;

  /// <summary>
  ///   SQLite error exception
  /// </summary>
  ESQLiteError = class(Exception)
  private
    FErrorCode: Integer;
  public
    constructor Create(AErrorCode: Integer; const AMessage: string);

    /// <summary>SQLite error code passed when the exception was created</summary>
    property ErrorCode: Integer read FErrorCode;
  end;

implementation

{ ESQLiteError }

constructor ESQLiteError.Create(AErrorCode: Integer; const AMessage: string);
begin
  inherited Create(AMessage);
  FErrorCode := AErrorCode;
end;

end.
