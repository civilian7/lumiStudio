{ 여러 행을 한 번에 고치되 하나라도 실패하면 모두 되돌리는 약속. 데이터 그리드가 여러 행에 붙여넣을 때 데이터셋에 묻는다. }
unit Data.RowBatch;

interface

{$REGION 'uses'}
uses
  Data.DB;
{$ENDREGION}

type
  /// <summary>확정이 실패한 뒤 저장된 값을 다시 읽지도 못했습니다. 모두 저장되었는지 하나도 저장되지 않았는지 알 수 없습니다.</summary>
  ERowBatchUnknown = class(EDatabaseError);

  /// <summary>고친 행들을 모두 남기거나 모두 되돌릴 수 있는 데이터셋이 구현한다.</summary>
  /// <remarks>
  ///   구현하지 않은 데이터셋(<c>TRestDataSet</c> 등)에는 그리드가 여러 행을 한꺼번에 쓰지 않는다. 순서:
  ///   <c>RowBatchError</c> 가 빈 글이면 <c>BeginRowBatch</c>, 행마다 <c>Edit</c>/<c>Post</c> 와 <c>CheckRowBatch</c>,
  ///   끝에 <c>CommitRowBatch</c>. 도중에 예외가 나면 <c>RollbackRowBatch</c>.
  /// </remarks>
  IRowBatch = interface
    ['{6E0C2B5B-52C7-4B0E-9A41-7F3D1B0A9C64}']
    /// <summary>지금 여러 행을 함께 저장할 수 없는 까닭. 할 수 있으면 빈 글.</summary>
    function  RowBatchError: string;
    /// <summary><c>Post</c> 가 데이터베이스에 바로 쓰는가. False 면 메모리의 행만 바뀐다(<c>CachedUpdates</c>, 메모리 표).</summary>
    function  RowBatchStores: Boolean;
    /// <summary>되돌아올 곳을 정한다.</summary>
    procedure BeginRowBatch;
    /// <summary>아직 모두 되돌릴 수 있는지 본다. 이벤트 처리기가 데이터셋이나 연결을 닫았으면 예외.</summary>
    procedure CheckRowBatch;
    /// <summary>모두 남긴다. 실패하면 모두 되돌린 뒤 예외를 낸다. 그 뒤에는 <c>RollbackRowBatch</c> 를 부르지 않는다.</summary>
    procedure CommitRowBatch;
    /// <summary>모두 되돌린다. 행의 값과 데이터베이스가 함께 처음으로 돌아간다. 고치던 행은 버린다.</summary>
    procedure RollbackRowBatch;
  end;

/// <summary>지금 이 데이터셋의 여러 행을 함께 저장할 수 없는 까닭. 할 수 있으면 빈 글.</summary>
/// <param name="ADataSet">물을 데이터셋.</param>
/// <param name="ABatch">할 수 있으면 그 데이터셋의 <c>IRowBatch</c>, 아니면 nil.</param>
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
