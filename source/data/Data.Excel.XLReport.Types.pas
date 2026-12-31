unit Data.Excel.XLReport.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   Kinds of report generation errors
  /// </summary>
  TXLReportError = (
    xreSuccess            =  0,
    xreTemplateOpenFailed = -1,
    xreJsonParseFailed    = -2,
    xreOutputSaveFailed   = -3,
    xreTemplateSyntax     = -4,
    xreJsonStructure      = -5,
    xreInternal           = -6
  );

  /// <summary>
  ///   Exception raised when report generation fails
  /// </summary>
  EXLReportException = class(Exception)
  private
    FErrorCode: TXLReportError;
  public
    constructor Create(AErrorCode: TXLReportError; const AMessage: string);
    /// <summary>
    ///   Error kind
    /// </summary>
    property ErrorCode: TXLReportError read FErrorCode;
  end;

implementation

constructor EXLReportException.Create(AErrorCode: TXLReportError; const AMessage: string);
begin
  inherited Create(AMessage);
  FErrorCode := AErrorCode;
end;

end.
