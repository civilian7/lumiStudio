/// <summary>The older name of Data.MemoryDataSet.TMemoryTable, for programs that use this unit.</summary>
unit Vcl.MemTable;

interface

{$REGION 'uses'}
uses
  Data.MemoryDataSet;
{$ENDREGION}

type
  /// <summary>The older name of TMemoryTable: the same class. New code says TMemoryTable (Data.MemoryDataSet).</summary>
  TMemTable = Data.MemoryDataSet.TMemoryTable;

implementation

end.
