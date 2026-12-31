/// <summary>
///   Common base of format writers. A descendant implements only one native side (WriteFile or WriteStream), and
///   the bridge of this base provides the other automatically.
///   - Text formats (CSV/JSON etc.): override WriteStream -> WriteFile is a TFileStream bridge
///   - xlsx (file-native): override WriteFile -> WriteStream is a temporary file->copy bridge
/// </summary>
unit Data.Export.Base;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Data.Export.Types;
{$ENDREGION}

type
  /// <summary>Format writer base — provides the file↔stream bridge.</summary>
  TExportFormatBase = class(TInterfacedObject, IExportFormat)
  public
    /// <summary>Format name. Implemented by the descendant class.</summary>
    function  FormatName: string; virtual; abstract;
    /// <summary>Default file extension. Implemented by the descendant class.</summary>
    function  FileExtension: string; virtual; abstract;
    /// <summary>Default: opens a TFileStream and delegates to WriteStream (for text formats).</summary>
    procedure WriteFile(const ASource: IExportSource; const AFileName: string; const AOptions: TExportOptions); virtual;
    /// <summary>Default: WriteFile to a temporary file, then copy into the stream (for file-native formats).</summary>
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions); virtual;
  end;

implementation

procedure TExportFormatBase.WriteFile(const ASource: IExportSource; const AFileName: string; const AOptions: TExportOptions);
begin
  var LStream := TFileStream.Create(AFileName, fmCreate);
  try
    WriteStream(ASource, LStream, AOptions);
  finally
    LStream.Free;
  end;
end;

procedure TExportFormatBase.WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
begin
  { 파일-네이티브 포맷(xlsx) 브리지 — 임시파일에 쓰고 스트림으로 복사한다. }
  var LTemp := TPath.GetTempFileName;
  try
    WriteFile(ASource, LTemp, AOptions);

    var LFile := TFileStream.Create(LTemp, fmOpenRead or fmShareDenyWrite);
    try
      AStream.CopyFrom(LFile, 0);
    finally
      LFile.Free;
    end;
  finally
    TFile.Delete(LTemp);
  end;
end;

end.
