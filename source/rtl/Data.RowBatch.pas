{ Contract for modifying several rows at once, reverting all if even one fails. A data grid asks the dataset when pasting into several rows. }
unit Data.RowBatch;

interface

{$REGION 'uses'}
uses
  Data.DB;
{$ENDREGION}

type
  /// <summary>After a failed commit, the saved values could not be read again either. It is unknown whether all were saved or none.</summary>
  ERowBatchUnknown = class(EDatabaseError);

  /// <summary>Implemented by datasets that can either keep all modified rows or revert them all.</summary>
  /// <remarks>
  ///   For datasets that do not implement it (<c>TRestDataSet</c> etc.), the grid does not write several rows at once.
  ///   Order: if <c>RowBatchError</c> is empty, <c>BeginRowBatch</c>, then <c>Edit</c>/<c>Post</c> and <c>CheckRowBatch</c>
  ///   per row, and <c>CommitRowBatch</c> at the end. If an exception happens midway, <c>RollbackRowBatch</c>.
  /// </remarks>
  IRowBatch = interface
    ['{6E0C2B5B-52C7-4B0E-9A41-7F3D1B0A9C64}']
    /// <summary>Why several rows cannot be saved together now. Empty text if it can.</summary>
    function  RowBatchError: string;
    /// <summary>Whether <c>Post</c> writes directly to the database. If False only the row in memory changes (<c>CachedUpdates</c>, memory table).</summary>
    function  RowBatchStores: Boolean;
    /// <summary>Sets the place to return to.</summary>
    procedure BeginRowBatch;
    /// <summary>Checks that everything can still be reverted. Raises if an event handler closed the dataset or the connection.</summary>
    procedure CheckRowBatch;
    /// <summary>Keeps all. On failure reverts all and raises. Do not call <c>RollbackRowBatch</c> after that.</summary>
    procedure CommitRowBatch;
    /// <summary>Reverts all. Row values and the database go back to the start together. The row being edited is discarded.</summary>
    procedure RollbackRowBatch;
  end;

/// <summary>Why several rows of this dataset cannot be saved together now. Empty text if it can.</summary>
/// <param name="ADataSet">Dataset to ask.</param>
/// <param name="ABatch">That dataset's <c>IRowBatch</c> if it can, otherwise nil.</param>
function RowBatchErrorOf(ADataSet: TDataSet; out ABatch: IRowBatch): string;

resourcestring
  SRowBatchUnsupported = '이 자료는 여러 행을 한 번에 되돌릴 수 없어 여러 행을 함께 저장하지 않습니다';
  SRowBatchLocked = '여러 행을 함께 저장하는 동안에는 자료를 다시 읽거나 변경 기록을 비울 수 없습니다';
  SRowBatchClosed = '여러 행을 함께 저장하는 동안 데이터셋이 닫혔습니다';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Lang;
{$ENDREGION}

function RowBatchErrorOf(ADataSet: TDataSet; out ABatch: IRowBatch): string;
begin
  ABatch := nil;
  if not Supports(ADataSet, IRowBatch, ABatch) then
  begin
    Exit(SRes(@SRowBatchUnsupported));
  end;

  Result := ABatch.RowBatchError;
  if Result <> '' then
  begin
    ABatch := nil;
  end;
end;

var
  RowBatchTexts: array[0..2] of TResStringItem;

initialization
  RowBatchTexts[0].Res := @SRowBatchUnsupported; RowBatchTexts[0].Name := 'SRowBatchUnsupported';
  RowBatchTexts[1].Res := @SRowBatchLocked; RowBatchTexts[1].Name := 'SRowBatchLocked';
  RowBatchTexts[2].Res := @SRowBatchClosed; RowBatchTexts[2].Name := 'SRowBatchClosed';
  RegisterLangStrings('Data.RowBatch', RowBatchTexts);

end.
