/// <summary>
///   The words for the error numbers of a Firebird server, which sends numbers only: its client library has the texts.
/// </summary>
/// <remarks>The texts are this driver's own and say what the server's do, not in the same words.</remarks>
unit Data.Sql.Firebird.Errors;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>The text of an error number with its arguments in place. Of a number that is not known: the number and the
///   arguments.</summary>
function FirebirdErrorText(ACode: Integer; const AArguments: TArray<string>): string;
/// <summary>The SQLSTATE of an error number, 'HY000' when there is no better one.</summary>
function FirebirdSqlState(ACode: Integer): string;

implementation

const
  { the numbers below begin here }
  FirstCode = 335544320;

type
  TErrorText = record
    Code: Integer;
    Text: string;
  end;
  TErrorState = record
    State: string;
    { numbers, and ranges of them }
    Codes: string;
  end;

const
  ErrorTexts: array[0..292] of TErrorText = (
    (Code: 3; Text: '@1 is not a database this server can open'),
    (Code: 4; Text: 'the connection to the database is not open'),
    (Code: 5; Text: 'the options of the connection are not valid'),
    (Code: 7; Text: 'invalid request handle'),
    (Code: 8; Text: 'invalid BLOB handle'),
    (Code: 9; Text: 'invalid BLOB ID'),
    (Code: 10; Text: 'an option of the transaction is not valid'),
    (Code: 12; Text: 'the transaction has ended or was never started'),
    (Code: 13; Text: 'internal consistency check of the server failed (@1)'),
    (Code: 14; Text: 'conversion error from string "@1"'),
    (Code: 15; Text: 'the database file seems to be damaged (@1)'),
    (Code: 16; Text: 'deadlock'),
    (Code: 22; Text: 'a trigger (@1) cancelled the action to keep the data intact'),
    (Code: 24; Text: 'I/O error during "@1" for the file "@2"'),
    (Code: 25; Text: 'lock conflict: another transaction holds the row, and this one does not wait'),
    (Code: 27; Text: 'the value "@2" is not allowed in the column @1'),
    (Code: 28; Text: 'there is no current row'),
    (Code: 29; Text: 'a value that must be unique exists already (the row that has it is visible to this transaction) in the index "@1"'),
    (Code: 31; Text: 'the change of the structure failed'),
    (Code: 32; Text: 'no permission for @1 access to @2 @3'),
    (Code: 39; Text: 'the column @1 cannot be changed'),
    (Code: 40; Text: 'the table cannot be changed'),
    (Code: 41; Text: 'a change in a transaction that only reads'),
    (Code: 42; Text: 'the view @1 cannot be changed'),
    (Code: 43; Text: 'no transaction for the request'),
    (Code: 54; Text: 'a row after the last one was asked for'),
    (Code: 55; Text: 'the database is not available'),
    (Code: 58; Text: 'the server does not support this feature'),
    (Code: 61; Text: 'a limit of the server is exceeded'),
    (Code: 62; Text: '@1'),
    (Code: 64; Text: 'internal error of the server'),
    (Code: 68; Text: 'a block is larger than the server allows'),
    (Code: 69; Text: 'a buffer of the server is full'),
    (Code: 74; Text: 'the file was made by a version of the server that this one cannot read'),
    (Code: 75; Text: 'the table @1 does not exist'),
    (Code: 76; Text: 'the column @1 does not exist in the table @2'),
    (Code: 84; Text: 'the database is damaged'),
    (Code: 86; Text: 'an index is damaged'),
    (Code: 94; Text: 'BLOBs and arrays are not supported for @1 operation'),
    (Code: 101; Text: 'the server refused the connection'),
    (Code: 107; Text: 'the operation on the data is not supported'),
    (Code: 110; Text: 'the server is out of memory'),
    (Code: 114; Text: 'the key is too long for the index "@1"'),
    (Code: 116; Text: 'SQL error code = @1'),
    (Code: 121; Text: 'the database was closed with errors'),
    (Code: 124; Text: 'the operation is not supported'),
    (Code: 126; Text: 'it cannot be changed'),
    (Code: 130; Text: '@1'),
    (Code: 131; Text: 'another transaction has changed the row meanwhile'),
    (Code: 133; Text: 'the object @1 is in use'),
    (Code: 134; Text: 'there is no filter that turns BLOBs of type @1 into @2'),
    (Code: 137; Text: 'a subscript is out of bounds'),
    (Code: 143; Text: 'the sequence @1 does not exist'),
    (Code: 145; Text: 'the type of the BLOB does not allow this'),
    (Code: 146; Text: 'violation of FOREIGN KEY constraint "@1" on table "@2"'),
    (Code: 148; Text: 'transaction @1 is @2'),
    (Code: 149; Text: 'the transaction is no longer valid and cannot be committed'),
    (Code: 152; Text: 'user name and password are not known to the server; ask the administrator of the database for a login'),
    (Code: 155; Text: 'the lock on the table @1 conflicts with another one'),
    (Code: 156; Text: 'the lock on the row conflicts with another one'),
    (Code: 157; Text: 'more than @1 indexes on a table'),
    (Code: 165; Text: 'invalid statement handle'),
    (Code: 186; Text: 'the database @1 is being shut down'),
    (Code: 189; Text: 'the character set @1 does not exist'),
    (Code: 190; Text: 'the time to wait for a lock has passed'),
    (Code: 191; Text: 'the procedure @1 does not exist'),
    (Code: 192; Text: 'the parameters do not match those of the procedure @1'),
    (Code: 196; Text: 'the exception @1 does not exist'),
    (Code: 197; Text: 'exception @1'),
    (Code: 208; Text: 'the database @1 is shut down'),
    (Code: 210; Text: 'a PRIMARY KEY that a FOREIGN KEY uses cannot be deleted'),
    (Code: 211; Text: 'a column of a PRIMARY or UNIQUE constraint must be NOT NULL'),
    (Code: 213; Text: 'the FOREIGN KEY names no PRIMARY or UNIQUE key of the other table'),
    (Code: 217; Text: 'a segment of an index that a constraint uses cannot be deleted'),
    (Code: 219; Text: 'an index that a constraint uses cannot be deleted'),
    (Code: 220; Text: 'an index that a constraint uses cannot be changed'),
    (Code: 223; Text: 'a column that a constraint uses cannot be deleted'),
    (Code: 224; Text: 'a column that a constraint uses cannot be renamed'),
    (Code: 226; Text: 'a view cannot have constraints'),
    (Code: 228; Text: 'the table has a PRIMARY KEY already'),
    (Code: 229; Text: 'a trigger of the system cannot be changed'),
    (Code: 230; Text: 'only the owner of a table can give it to another'),
    (Code: 231; Text: 'the object for GRANT does not exist'),
    (Code: 232; Text: 'the column for GRANT does not exist'),
    (Code: 233; Text: 'the user has no right to GRANT this'),
    (Code: 238; Text: 'operation violates CHECK constraint @1 on view or table @2'),
    (Code: 240; Text: 'the database @1 will be shut down in @2 seconds'),
    (Code: 245; Text: 'a character cannot be written in the other character set'),
    (Code: 248; Text: 'the text type @1 does not exist here'),
    (Code: 249; Text: 'Dynamic SQL Error'),
    (Code: 250; Text: 'invalid command'),
    (Code: 251; Text: 'the type of a constant is not known'),
    (Code: 252; Text: 'invalid reference to a cursor'),
    (Code: 253; Text: 'the type of a value is not known'),
    (Code: 254; Text: 'invalid declaration of a cursor'),
    (Code: 255; Text: 'the rows of the cursor @1 cannot be changed'),
    (Code: 256; Text: 'the cursor is open already'),
    (Code: 257; Text: 'the cursor is closed already'),
    (Code: 258; Text: 'column unknown'),
    (Code: 260; Text: 'table unknown'),
    (Code: 261; Text: 'procedure unknown'),
    (Code: 262; Text: 'request unknown'),
    (Code: 263; Text: 'the description of the values is not valid'),
    (Code: 264; Text: 'the number of columns and of values differs'),
    (Code: 265; Text: 'invalid statement handle'),
    (Code: 266; Text: 'function unknown'),
    (Code: 267; Text: 'the column is not a BLOB'),
    (Code: 270; Text: 'an option is given more than once'),
    (Code: 271; Text: 'unknown option of a transaction'),
    (Code: 272; Text: 'invalid reference to an array'),
    (Code: 275; Text: 'trigger unknown'),
    (Code: 276; Text: 'a subquery is not allowed here'),
    (Code: 277; Text: 'CREATE DATABASE cannot be prepared'),
    (Code: 278; Text: 'a column of the view that is an expression needs a name'),
    (Code: 279; Text: 'the number of columns does not match the list after SELECT'),
    (Code: 280; Text: 'WITH CHECK OPTION wants plain columns'),
    (Code: 281; Text: 'WITH CHECK OPTION wants a WHERE'),
    (Code: 282; Text: 'WITH CHECK OPTION wants a single table'),
    (Code: 284; Text: 'the FOREIGN KEY has another number of columns than the PRIMARY KEY'),
    (Code: 286; Text: 'the expression is not supported'),
    (Code: 288; Text: 'unexpected end of command'),
    (Code: 289; Text: 'INDEX @1'),
    (Code: 290; Text: 'EXCEPTION @1'),
    (Code: 291; Text: 'COLUMN @1'),
    (Code: 292; Text: 'token unknown'),
    (Code: 293; Text: 'this UNION is not supported'),
    (Code: 294; Text: 'this construct is not supported'),
    (Code: 295; Text: 'a column beside an aggregate function is not in GROUP BY'),
    (Code: 296; Text: 'invalid reference to a column'),
    (Code: 297; Text: 'invalid ORDER BY'),
    (Code: 300; Text: 'the alias @1 is used twice in the statement'),
    (Code: 301; Text: 'the alias @1 is also a procedure in the statement'),
    (Code: 302; Text: 'the alias @1 is also a table in the statement'),
    (Code: 303; Text: 'VALUE is not allowed here'),
    (Code: 304; Text: 'the index @1 has no columns'),
    (Code: 306; Text: 'TABLE @1'),
    (Code: 307; Text: 'PROCEDURE @1'),
    (Code: 308; Text: 'the index @1 cannot be created'),
    (Code: 310; Text: 'there are @1 dependencies'),
    (Code: 311; Text: 'the index @1 has too many columns'),
    (Code: 314; Text: 'token unknown - line @1, column @2'),
    (Code: 315; Text: 'there is no table or alias @1 here'),
    (Code: 316; Text: 'there is no index @1 for the table @2'),
    (Code: 317; Text: '@1 is missing in the PLAN'),
    (Code: 318; Text: '@1 is more than once in the PLAN'),
    (Code: 319; Text: '@1 is in the PLAN but not in the FROM list'),
    (Code: 320; Text: 'CHARACTER SET or COLLATE is not allowed here'),
    (Code: 321; Text: 'the domain or column @1 does not exist'),
    (Code: 322; Text: 'the index @1 cannot be used in this PLAN'),
    (Code: 323; Text: 'the table @1 is there twice; give aliases'),
    (Code: 326; Text: 'the database or file exists already'),
    (Code: 332; Text: 'a subquery that may give one row gave several'),
    (Code: 336; Text: 'the variable @1 has the name of a parameter of the procedure'),
    (Code: 337; Text: 'arrays, BLOBs and dates cannot be calculated with'),
    (Code: 338; Text: '@1 is not a table of the view'),
    (Code: 339; Text: '@1 is twice in the view; give aliases'),
    (Code: 342; Text: 'the BLOB SUB_TYPE @1 does not exist'),
    (Code: 344; Text: '@1 is given twice'),
    (Code: 345; Text: 'violation of PRIMARY or UNIQUE KEY constraint "@1" on table "@2"'),
    (Code: 348; Text: 'the procedure @1 gives no values'),
    (Code: 349; Text: 'the numbers of columns and variables differ'),
    (Code: 350; Text: 'a BLOB cannot be in the index @1'),
    (Code: 351; Text: 'an array cannot be in the index @1'),
    (Code: 352; Text: 'the index @1 names columns that do not exist'),
    (Code: 353; Text: 'it cannot be deleted'),
    (Code: 354; Text: 'the last column of a table cannot be deleted'),
    (Code: 355; Text: 'error while sorting'),
    (Code: 356; Text: 'not enough memory to sort'),
    (Code: 357; Text: 'the structure was changed too often: back the database up and restore it'),
    (Code: 361; Text: 'a row of @1 bytes is too long'),
    (Code: 363; Text: 'too many nested requests (endless recursion?)'),
    (Code: 364; Text: 'no access to the column @1 of the view @2'),
    (Code: 377; Text: 'the precision must be from 1 to 18'),
    (Code: 378; Text: 'the scale must be from 0 to the precision'),
    (Code: 382; Text: 'invalid ESCAPE'),
    (Code: 387; Text: 'the user has no right to GRANT on the table of the view'),
    (Code: 388; Text: 'the column name is ambiguous'),
    (Code: 389; Text: 'an aggregate function is not allowed here'),
    (Code: 392; Text: 'a positive value is expected'),
    (Code: 394; Text: 'invalid BLOB ID'),
    (Code: 400; Text: 'the library @1 cannot be loaded'),
    (Code: 408; Text: 'an index that a constraint uses cannot be deactivated'),
    (Code: 409; Text: 'the index of a PRIMARY or UNIQUE key cannot be deactivated'),
    (Code: 413; Text: 'a file could not be created'),
    (Code: 414; Text: 'a file could not be opened'),
    (Code: 416; Text: 'a file could not be read'),
    (Code: 417; Text: 'a file could not be written'),
    (Code: 418; Text: 'a file could not be deleted'),
    (Code: 419; Text: 'a file could not be accessed'),
    (Code: 421; Text: 'connection lost to database'),
    (Code: 424; Text: 'the server has no room for another user'),
    (Code: 425; Text: 'the login @1 is also the name of a role'),
    (Code: 426; Text: 'REFERENCES without a column wants a PRIMARY KEY in the other table'),
    (Code: 429; Text: 'a user name is needed'),
    (Code: 430; Text: 'a password is needed'),
    (Code: 432; Text: 'the user exists already'),
    (Code: 433; Text: 'the user does not exist'),
    (Code: 439; Text: 'a NOT NULL column cannot have NULL as its default'),
    (Code: 440; Text: 'invalid clause ''@1'''),
    (Code: 443; Text: 'in this SQL dialect a text stands in single quotes, not in double ones'),
    (Code: 445; Text: 'a change in a database that can only be read'),
    (Code: 446; Text: 'the database does not support the SQL dialect @1'),
    (Code: 450; Text: 'a place outside of an array was addressed'),
    (Code: 452; Text: 'division by zero (floating point)'),
    (Code: 455; Text: 'a floating-point number is too large'),
    (Code: 457; Text: 'a floating-point number is too small'),
    (Code: 458; Text: 'division by zero'),
    (Code: 459; Text: 'a whole number is out of the range of its type'),
    (Code: 468; Text: 'the operation is not allowed: it needs the rights of an administrator or of the owner'),
    (Code: 469; Text: 'the value has no such part to EXTRACT'),
    (Code: 471; Text: 'the file @1 is in use by another program'),
    (Code: 473; Text: 'the SQL dialect of the database does not allow this change'),
    (Code: 474; Text: 'operation was cancelled'),
    (Code: 478; Text: 'an object depends on a change that is not committed; commit first'),
    (Code: 480; Text: 'too many tables in the statement'),
    (Code: 481; Text: 'the type cannot be calculated with'),
    (Code: 484; Text: 'the database @1 cannot be created'),
    (Code: 490; Text: 'a date is out of range'),
    (Code: 493; Text: 'this type is not supported in BETWEEN'),
    (Code: 495; Text: 'GENERATOR @1'),
    (Code: 497; Text: 'FETCH and FIRST want a whole number, 0 or more'),
    (Code: 498; Text: 'OFFSET and SKIP want a whole number, 0 or more'),
    (Code: 500; Text: 'there is no savepoint @1 in the transaction'),
    (Code: 501; Text: 'the number of a column in @1 is not in the list after SELECT'),
    (Code: 504; Text: 'a column in @1 is neither in an aggregate function nor in GROUP BY'),
    (Code: 505; Text: 'a column in @1 is neither an aggregate function nor part of GROUP BY'),
    (Code: 514; Text: 'the cursor is not open'),
    (Code: 516; Text: 'joined texts are longer than the server allows'),
    (Code: 518; Text: 'violation of a FOREIGN KEY: the row it refers to does not exist'),
    (Code: 519; Text: 'violation of a FOREIGN KEY: other rows refer to this one'),
    (Code: 520; Text: 'it cannot be changed'),
    (Code: 521; Text: 'the cursor is open already'),
    (Code: 522; Text: '@1'),
    (Code: 523; Text: 'the context variable ''@1'' does not exist in ''@2'''),
    (Code: 524; Text: 'there is no ''@1'' for @2'),
    (Code: 528; Text: 'exception @1'),
    (Code: 529; Text: 'the text has bytes that are no characters of its character set'),
    (Code: 530; Text: 'the values given back do not match those of the procedure @1'),
    (Code: 531; Text: 'unexpected end of command - line @1, column @2'),
    (Code: 532; Text: 'the column @1 of the FOREIGN KEY has another type than the key'),
    (Code: 534; Text: 'the character set @1 is not installed'),
    (Code: 536; Text: 'the connection was shut down by the server'),
    (Code: 537; Text: 'the BLOB is too large'),
    (Code: 538; Text: 'a table needs a column that is not computed'),
    (Code: 540; Text: 'a value cannot be turned into a BLOB (subtype @1)'),
    (Code: 542; Text: 'these rows cannot be locked'),
    (Code: 543; Text: 'the foreign key @1 cannot be created: the key it refers to is not active'),
    (Code: 546; Text: '@1 cannot depend on @2'),
    (Code: 549; Text: 'the type @1 cannot be sorted'),
    (Code: 551; Text: 'DOMAIN @1'),
    (Code: 552; Text: 'the domain @1 does not exist'),
    (Code: 557; Text: 'the key of the index is too long'),
    (Code: 558; Text: 'the other transaction is number @1'),
    (Code: 559; Text: 'the value "@2" is not allowed in the variable @1'),
    (Code: 560; Text: 'the value "@2" is not allowed: @1'),
    (Code: 563; Text: 'the column @1 does not exist in the procedure @2'),
    (Code: 564; Text: 'invalid pattern of SIMILAR TO'),
    (Code: 592; Text: 'a time is out of range'),
    (Code: 593; Text: 'a date with time is out of range'),
    (Code: 594; Text: 'string right truncation'),
    (Code: 595; Text: 'a BLOB is too long to become a text'),
    (Code: 596; Text: 'a number is out of range'),
    (Code: 598; Text: 'the connection is busy'),
    (Code: 601; Text: 'EXECUTE STATEMENT failed at @1: @2 (data source @3)'),
    (Code: 606; Text: 'EXECUTE STATEMENT failed at @1: @2 (statement @3, data source @4)'),
    (Code: 607; Text: 'the number of parameters does not match'),
    (Code: 608; Text: 'the number of results does not match'),
    (Code: 609; Text: 'the parameter ''@1'' has no value'),
    (Code: 613; Text: 'nothing to cancel'),
    (Code: 615; Text: 'a computed column depends on itself'),
    (Code: 616; Text: 'error of the security database'),
    (Code: 617; Text: 'these types cannot be added to or taken from a date or time'),
    (Code: 651; Text: 'the server @1 is shut down'),
    (Code: 652; Text: 'invalid address of a database'),
    (Code: 669; Text: '@1 of the table @2 cannot become NOT NULL: there are NULLs in it'),
    (Code: 713; Text: 'expected length @1, actual @2'),
    (Code: 738; Text: 'only the owner can give it to another'),
    (Code: 744; Text: 'client and server do not agree on the encryption'),
    (Code: 745; Text: 'the server wants an encrypted connection'),
    (Code: 752; Text: 'the key is @1'),
    (Code: 774; Text: 'no permission for this operation'),
    (Code: 785; Text: 'a database was shut down while its logins were read'),
    (Code: 786; Text: 'the login failed in the server; its firebird.log says why'),
    (Code: 792; Text: 'the system privilege @1 is missing'),
    (Code: 795; Text: 'only SELECT opens a cursor'),
    (Code: 806; Text: 'the SQL statement is too long, the limit is @1 bytes'),
    (Code: 807; Text: 'the time limit of the server''s configuration has passed'),
    (Code: 808; Text: 'the time limit of the connection has passed'),
    (Code: 809; Text: 'the time limit of the statement has passed'),
    (Code: 811; Text: 'the connection was idle for too long'),
    (Code: 812; Text: 'the database is shut down'),
    (Code: 813; Text: 'the server is shut down'),
    (Code: 884; Text: 'the key of the encrypted database is missing')
  );

  ErrorStates: array[0..83] of TErrorState = (
    (State: '01000'; Codes: '18,34,46-47,482,888'),
    (State: '01002'; Codes: '37,886'),
    (State: '01004'; Codes: '946-948'),
    (State: '01007'; Codes: '231-233,387'),
    (State: '01102'; Codes: '889'),
    (State: '02000'; Codes: '848'),
    (State: '07000'; Codes: '730-731'),
    (State: '07001'; Codes: '192,781,866-867'),
    (State: '07002'; Codes: '60,263,279,349,530,851-852'),
    (State: '07003'; Codes: '865'),
    (State: '07005'; Codes: '795'),
    (State: '08001'; Codes: '24,55,386,413-414,424,652'),
    (State: '08002'; Codes: '682'),
    (State: '08003'; Codes: '4,536,810-813,931,952'),
    (State: '08004'; Codes: '101,654,757,761-764,777,785,860,884,939-940'),
    (State: '08006'; Codes: '384,399,401-407,421,651,655,672,786-788,850,853-854,960-961'),
    (State: '08007'; Codes: '121,515'),
    (State: '0A000'; Codes: '58,670,758,768-769,778-779,791'),
    (State: '0B000'; Codes: '932'),
    (State: '0P000'; Codes: '770-771'),
    (State: '21000'; Codes: '332,949'),
    (State: '21S01'; Codes: '264'),
    (State: '22000'; Codes: '1,28,290,449-451,453-454,456,529,541,703,820-821,841-844,856-859,861-862,868-877,910,941'),
    (State: '22001'; Codes: '594-595,720'),
    (State: '22002'; Codes: '690'),
    (State: '22003'; Codes: '379-381,455,457,459,596,692-695,822-823'),
    (State: '22006'; Codes: '669'),
    (State: '22007'; Codes: '539'),
    (State: '22008'; Codes: '481,490,592-593'),
    (State: '22009'; Codes: '893-895'),
    (State: '2200G'; Codes: '691'),
    (State: '22011'; Codes: '517,533'),
    (State: '22012'; Codes: '452,458,819'),
    (State: '22018'; Codes: '14,245'),
    (State: '22021'; Codes: '268-269,320,535,840'),
    (State: '22023'; Codes: '896-909,911-930,937-938,954,956'),
    (State: '22024'; Codes: '958-959'),
    (State: '22025'; Codes: '382'),
    (State: '22026'; Codes: '855'),
    (State: '23000'; Codes: '27,29,146,223-224,238,345'),
    (State: '24000'; Codes: '255-257,368,514,521,700'),
    (State: '25000'; Codes: '43,88-89,98-100,149,271'),
    (State: '25006'; Codes: '41'),
    (State: '25S02'; Codes: '127,683,887'),
    (State: '26000'; Codes: '165,729'),
    (State: '27000'; Codes: '22,1005'),
    (State: '28000'; Codes: '32,152,209,230,234-235,333-334,422,425,427-430,432-437,468,470,511,616,667,709,713-714,716,738,' +
      '740-750,792,794,845,883,934'),
    (State: '2C000'; Codes: '189,534,784'),
    (State: '2F000'; Codes: '556,674-676,711'),
    (State: '34000'; Codes: '254'),
    (State: '38000'; Codes: '299,420,489,496'),
    (State: '39000'; Codes: '118-119,266,599,612,614,662-663,677-681,684,724'),
    (State: '3B000'; Codes: '500'),
    (State: '40001'; Codes: '16,25,112,131,155-156,190,542,776'),
    (State: '42000'; Codes: '7-9,31,39-40,42,83,85,94,107,114,124-126,133,137-138,143,145,187-188,191,210-214,217-220,' +
      '225-227,242,248-250,261-262,267,270,274,276-278,280-286,288-289,291-295,297,300-304,307-308,' +
      '310,312,314,316,321-323,327,329,331,335,338-340,342,344,348,350-352,354,362,389,392,395,398,' +
      '408-409,423,426,431,439-440,443,445,466-467,469,473,478,485,491,498,501-510,518-519,527,' +
      '531-532,538,543,545,548-549,552,559-560,564,600-609,615,617-649,656-659,661,664,666,668,689,' +
      '698-699,704,706-708,710,726-728,756,774-775,783,796-805,814-817,824-837,849,891,933,935-936,' +
      '942-945,963-964,967-968,988-991'),
    (State: '42702'; Codes: '388,773'),
    (State: '42818'; Codes: '721-722,725'),
    (State: '42S01'; Codes: '759'),
    (State: '42S02'; Codes: '75,260,315,760'),
    (State: '42S11'; Codes: '228'),
    (State: '42S12'; Codes: '151'),
    (State: '42S22'; Codes: '76,258,296,364,563'),
    (State: '44000'; Codes: '215-216,221-222'),
    (State: '54000'; Codes: '61,68,157,273,341,357,361,499,525,537,544,553-554,557,790,863,878-879,881-882'),
    (State: '54001'; Codes: '343,363,480,806,1028'),
    (State: '54011'; Codes: '311'),
    (State: 'HY001'; Codes: '69,110,356,461,611'),
    (State: 'HY004'; Codes: '251,253,493'),
    (State: 'HY007'; Codes: '391,751-752'),
    (State: 'HY008'; Codes: '474,807-809'),
    (State: 'HY010'; Codes: '598,864'),
    (State: 'HY013'; Codes: '198,370-371,397'),
    (State: 'HY015'; Codes: '252'),
    (State: 'HY018'; Codes: '613,697'),
    (State: 'HY021'; Codes: '732'),
    (State: 'HY024'; Codes: '715,717,719,885'),
    (State: 'HY104'; Codes: '377-378,818,838'),
    (State: 'HY106'; Codes: '673'),
    (State: 'HY109'; Codes: '54,324,718,772'),
    (State: 'HY111'; Codes: '153'),
    (State: 'HYT00'; Codes: '597'),
    (State: 'XX000'; Codes: '13,64-65,67,72,77-82,84,96-97,102-103,184,193,259,360,702,723,733-737,789,793,846-847,880,950,' +
      '953'),
    (State: 'XX001'; Codes: '15,26,95'),
    (State: 'XX002'; Codes: '86')
  );

function FirebirdErrorText(ACode: Integer; const AArguments: TArray<string>): string;
begin
  { the list is in order }
  var Low_ := 0;
  var High_ := High(ErrorTexts);
  while Low_ <= High_ do
  begin
    var Middle := (Low_ + High_) div 2;
    if ErrorTexts[Middle].Code = ACode - FirstCode then
    begin
      Result := ErrorTexts[Middle].Text;
      { split first: an argument may have an @ of its own }
      var Parts := Result.Split(['@']);
      Result := Parts[0];
      for var I := 1 to High(Parts) do
      begin
        var Number := Ord(Parts[I][1]) - Ord('1');
        Result := Result + (if Number < Length(AArguments) then AArguments[Number] else '') + Copy(Parts[I], 2, MaxInt);
      end;
      Exit;
    end;
    if ErrorTexts[Middle].Code < ACode - FirstCode then
      Low_ := Middle + 1
    else
      High_ := Middle - 1;
  end;
  Result := Format('Firebird error %d', [ACode]) + (if AArguments = nil then '' else ': ' + string.Join(', ', AArguments));
end;

function FirebirdSqlState(ACode: Integer): string;
begin
  var Number := ACode - FirstCode;
  for var Each in ErrorStates do
    for var Part in Each.Codes.Split([',']) do
    begin
      var Ends := Part.Split(['-']);
      if (Number >= StrToInt(Ends[0])) and (Number <= StrToInt(Ends[High(Ends)])) then
        Exit(Each.State);
    end;
  Result := 'HY000';
end;

end.
