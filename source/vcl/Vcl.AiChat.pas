unit Vcl.AiChat;

{ A chat with an AI service, drawn by the platform itself (no web view): TAiChat on a form, a provider, and it is there.

    AiChat1.Provider := TLocalAiProvider.Create(TLocalAiProvider.LlamaServerUrl);   // or TClaudeProvider, TClaudeCodeProvider

  The conversation is AI.Conversation's TAiConversation, whichever service is behind it; the answers are read as
  Markdown (headings, lists, tables, code). A picture in an answer is never fetched, a link opens only when clicked and
  only http, https and mailto. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  Vcl.Base.Controls,
  Vcl.EditTarget,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Timers,
  Vcl.Direct2D,
  Vcl.HtmlText,
  Vcl.ScrollControl,
  Vcl.ButtonTypes,
  Vcl.Buttons,
  Vcl.Memo,
  Vcl.UIAProvider,

  AI.Client,
  AI.Conversation;
{$ENDREGION}

type
  TAiChat = class;

  { what a click in the messages does }
  TAiChatAction = (caCopyMessage, caCopyCode, caAskAgain);

  TAiChatLinkEvent = procedure(ASender: TObject; const AHref: string; var ADone: Boolean) of object;

  { the messages, the oldest on top. TAiChat has one; it is not used alone }
  TAiChatView = class(TScrollControl, IAccessibleControl, IEditTarget)
  strict private
    type
      TActionSpot = record
        Action: TAiChatAction;
        { in the message, from its top }
        Rect: TRect;
        SegmentNo: Integer;
      end;
      { a run of blocks, or one block of code }
      TSegment = record
        Blocks: TArray<THtmlBlock>;
        IsCode: Boolean;
        Top, Height: Integer;
      end;
      { a message laid out for the current width, font and theme }
      TItem = class
        Source: TAiMessage;
        Top, Height: Integer;
        { the text's, and the bubble around it when the user wrote it; from the message's top }
        TextRect, BubbleRect: TRect;
        FileRects: TArray<TRect>;
        Segments: TArray<TSegment>;
        NoteTop: Integer;
        Note, NoteDetail: TArray<THtmlBlock>;
        Spots: TArray<TActionSpot>;
        IsLaidOut: Boolean;
        { where each word and link is, from the message's top: found when the mouse first needs it }
        HasHits: Boolean;
        Words: TList<THtmlWordHit>;
        Links: TList<THtmlLinkHit>;
        Pictures: TArray<ID2D1Bitmap>;
        constructor Create(ASource: TAiMessage);
        destructor Destroy; override;
      end;
      TPlace = record
        ItemNo, WordNo, Caret: Integer;
      end;
    var
      FChat: TAiChat;
      FItems: TObjectList<TItem>;
      FLaidOutWidth: Integer;
      FMonoFont: string;
      FGoesToEnd: Boolean;
      FPulse: TTimer;
      FPulseNo: Integer;
      FTextCame: Boolean;
      FAutoScroll: TTimer;
      FLastDeviceGen: Cardinal;
      FAnchor, FFocus: TPlace;
      FIsSelecting: Boolean;
      FHotItemNo, FHotSpotNo: Integer;
      FCopiedItemNo, FCopiedSpotNo: Integer;
      FCopiedAt: UInt64;
    procedure AutoScrollTick(ASender: TObject);
    function Colors: THtmlDocColors;
    procedure CollectHits(AItem: TItem);
    procedure DrawItem(AItemNo: Integer; const AView: TRect);
    procedure DrawSelection(AItemNo: Integer; const AView: TRect);
    procedure LayOut(const AView: TRect);
    procedure LayOutItem(AItem: TItem; const AView: TRect; AIsLast: Boolean);
    function LinkAt(AX, AY: Integer): string;
    procedure NeedHits(AFrom, ATo: Integer);
    procedure OpenLink(const AHref: string);
    function PlaceAt(AX, AY: Integer; out APlace: TPlace): Boolean;
    procedure Pulse(ASender: TObject);
    procedure RunSpot(AItemNo, ASpotNo: Integer);
    function SelectionOrdered(out AFrom, ATo: TPlace): Boolean;
    function SpotAt(AX, AY: Integer; out AItemNo, ASpotNo: Integer): Boolean;
    procedure TrackSelection(AX, AY: Integer);
    procedure WMDropFiles(var AMsg: TMessage); message WM_DROPFILES;
    procedure WMContextMenu(var AMsg: TWMContextMenu); message WM_CONTEXTMENU;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure CreateWnd; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { the conversation changed }
    procedure Sync(AChange: TAiConversationChange);
    procedure LayOutAgain;

    function SelectedText: string;
    procedure SelectNone;

    // IAccessibleControl
    function UIARole: TUIARole;
    function UIAName: string;
    function UIAValue: string;
    function UIAPatterns: TUIAPatterns;
    function UIAEnabled: Boolean;
    procedure UIAInvoke;
    function UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    // IEditTarget: what is shown is read, copied and selected
    function CanCut: Boolean;
    function CanCopy: Boolean;
    function CanPaste: Boolean;
    function CanDelete: Boolean;
    function CanSelectAll: Boolean;
    procedure EditCut;
    procedure EditCopy;
    procedure EditPaste;
    procedure EditDelete;
    procedure EditSelectAll;
  end;

  { where the question is written: Enter sends it, Shift+Enter begins a line }
  TAiChatInput = class(TMemo)
  strict private
    FChat: TAiChat;
    procedure WMDropFiles(var AMsg: TMessage); message WM_DROPFILES;
  protected
    procedure CreateWnd; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
  public
    constructor CreateFor(AChat: TAiChat);
    { for the lines there are, between one and AMostLines }
    function WantedHeight(AMostLines: Integer): Integer;
  end;

  { the files that go with the next question; a click on one takes it away }
  TAiChatFiles = class(TCustomControl)
  strict private
    FChat: TAiChat;
    FHotNo: Integer;
    function RectOf(AFileNo: Integer): TRect;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
  public
    constructor CreateFor(AChat: TAiChat);
  end;

  TAiChatAnswerEvent = procedure(ASender: TObject; AAnswer: TAiMessage) of object;
  { before a question goes: the text may be changed, or nothing sent }
  TAiChatSendEvent = procedure(ASender: TObject; var AText: string; var AAllow: Boolean) of object;

  /// <summary>A chat window for talking with an AI. Give <c>Provider</c> a service.</summary>
  [ComponentPlatforms(pfidWindows)]
  TAiChat = class(TCustomControl)
  strict private
    FConversation: TAiConversation;
    FView: TAiChatView;
    FInput: TAiChatInput;
    FFilesBar: TAiChatFiles;
    FAttachButton, FSendButton: TButton;
    FFiles: TArray<TAiAttachment>;
    FAllowsFiles: Boolean;
    FIsArranging: Boolean;
    FOnAnswer: TAiChatAnswerEvent;
    FOnLinkClick: TAiChatLinkEvent;
    FOnSend: TAiChatSendEvent;
    procedure AttachClicked(ASender: TObject);
    procedure ConversationChanged(ASender: TObject; AChange: TAiConversationChange);
    function GetEffort: TAiEffort;
    function GetInstructions: string;
    function GetMaxEarlierQuestions: Integer;
    function GetMaxTokens: Integer;
    function GetModel: string;
    function GetPlaceholder: string;
    function GetProvider: IAiProvider;
    procedure InputChanged(ASender: TObject);
    procedure SendClicked(ASender: TObject);
    procedure SetAllowsFiles(AValue: Boolean);
    procedure SetEffort(AValue: TAiEffort);
    procedure SetInstructions(const AValue: string);
    procedure SetMaxEarlierQuestions(AValue: Integer);
    procedure SetMaxTokens(AValue: Integer);
    procedure SetModel(const AValue: string);
    procedure SetPlaceholder(const AValue: string);
    procedure SetProvider(const AValue: IAiProvider);
    function TrySend(const AText: string): Boolean;
    procedure UpdateButtons;
  protected
    procedure ApplyLanguage; override;
    procedure Arrange;
    procedure CreateWnd; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    function PaintedBgColor: TColor; override;
    procedure Resize; override;
    { files dropped or pasted: one that is no picture, PDF or text is told to the user }
    procedure AttachFiles(const AFileNames: TArray<string>);
    function PasteFiles: Boolean;
    procedure SendInput;
    procedure RemoveFile(AFileNo: Integer);
    procedure DoLinkClick(const AHref: string; var ADone: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function AutomationKind: Vcl.Base.Controls.TAutomationKind; override;
    procedure SetFocus; override;

    { asks as if it had been typed }
    procedure Send(const AText: string);
    { goes with the next question; EAiRequest when it is no picture, PDF or text }
    procedure Attach(const AAttachment: TAiAttachment);
    procedure ClearFiles;

    { Claude, a local model ...: the conversation goes on with the new one }
    property Provider: IAiProvider read GetProvider write SetProvider;
    { the messages: Clear for a new conversation, ToJson and LoadFromJson to keep it. Its OnChange is the control's }
    property Conversation: TAiConversation read FConversation;
    property Files: TArray<TAiAttachment> read FFiles;
    property Input: TAiChatInput read FInput;
    property View: TAiChatView read FView;
  published
    { may files and pictures go with a question? }
    property AllowsFiles: Boolean read FAllowsFiles write SetAllowsFiles default True;
    property Effort: TAiEffort read GetEffort write SetEffort default aeMedium;
    { who the model is and what holds for every answer }
    property Instructions: string read GetInstructions write SetInstructions;
    { how many earlier questions go with a new one; 0 for all }
    property MaxEarlierQuestions: Integer read GetMaxEarlierQuestions write SetMaxEarlierQuestions default 0;
    property MaxTokens: Integer read GetMaxTokens write SetMaxTokens default 16000;
    { '' for the provider's own }
    property Model: string read GetModel write SetModel;
    property Placeholder: string read GetPlaceholder write SetPlaceholder;
    property Align;
    property Anchors;
    property Enabled;
    property Font;
    property ParentFont;
    property TabOrder;
    property Visible;
    { an answer is over, well or not: its Outcome }
    property OnAnswer: TAiChatAnswerEvent read FOnAnswer write FOnAnswer;
    { ADone keeps the link from being opened }
    property OnLinkClick: TAiChatLinkEvent read FOnLinkClick write FOnLinkClick;
    property OnSend: TAiChatSendEvent read FOnSend write FOnSend;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.IOUtils,
  System.Markdown,
  System.Lang,
  System.ShellExecute,
  Winapi.ShellAPI,
  Vcl.Graphics,
  Vcl.Color,
  Vcl.Clipbrd,
  Vcl.Style,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.Wic,
  Vcl.WinForms,
  Vcl.Bar,
  Vcl.Dialogs;
{$ENDREGION}

const
  { all at 96 DPI }
  ViewMargin = 16;
  MessageGap = 20;
  BubblePadX = 14;
  BubblePadY = 9;
  SegmentGap = 10;
  PictureSize = 120;
  FileHeight = 28;
  FileGap = 6;
  IconSize = 16;
  SpotSize = 24;
  ButtonSize = 34;
  InputGap = 6;
  { a longer line is hard to read }
  WidestText = 820;
  MostInputLines = 8;
  { how often a coming answer is laid out anew }
  PulseMs = 100;
  { how long a copied text's button shows that it was }
  CopiedMs = 1500;
  PartNone = -1;

resourcestring
  SAiChatSend = '보내기';
  SAiChatStop = '중지';
  SAiChatAttach = '파일 첨부';
  SAiChatRemoveFile = '%s 빼기';
  SAiChatCopy = '복사';
  SAiChatCopyCode = '코드 복사';
  SAiChatSelectAll = '모두 선택';
  SAiChatAskAgain = '다시 답하기';
  SAiChatMessages = '대화';
  SAiChatUser = '나';
  SAiChatModel = 'AI';
  SAiChatFilter = '그림, PDF, 텍스트|*.jpg;*.jpeg;*.png;*.gif;*.webp;*.pdf;*.txt;*.md;*.csv;*.json;*.xml;*.log|모든 파일|*.*';
  SAiChatFileProblem = '%s 파일은 첨부할 수 없습니다. 그림(JPEG, PNG, GIF, WebP), PDF, 1MB 이하의 텍스트만 됩니다.';
  SAiChatTruncated = '답이 길어 중간에 끊겼습니다.';
  SAiChatNoRoom = '답을 쓰기 전에 길이 한도에 이르렀습니다.';
  SAiChatRefused = 'AI가 답을 거절했습니다.';
  SAiChatNoKey = 'API 키가 없거나 맞지 않습니다.';
  SAiChatNotInstalled = 'AI를 실행할 프로그램이 설치되어 있지 않습니다.';
  SAiChatNoCredit = '사용 한도에 이르렀거나 잔액이 없습니다.';
  SAiChatBusy = '서비스가 붐빕니다. 잠시 뒤에 다시 시도하세요.';
  SAiChatOffline = '서비스에 연결하지 못했습니다.';
  SAiChatTimedOut = '제시간에 답이 오지 않았습니다.';
  SAiChatCancelled = '중지했습니다.';
  SAiChatInvalid = '서비스가 질문을 처리하지 못했습니다.';

function OutcomeText(AMessage: TAiMessage): string;
begin
  case AMessage.Outcome of
    aoDone: Result := '';
    { a model's thinking counts too: it may leave nothing for the answer }
    aoTruncated: Result := if Trim(AMessage.Text) = '' then SRes(@SAiChatNoRoom) else SRes(@SAiChatTruncated);
    aoRefused: Result := SRes(@SAiChatRefused);
    aoKeyRejected: Result := SRes(@SAiChatNoKey);
    aoNotInstalled: Result := SRes(@SAiChatNotInstalled);
    aoNoCredit: Result := SRes(@SAiChatNoCredit);
    aoBusy: Result := SRes(@SAiChatBusy);
    aoOffline: Result := SRes(@SAiChatOffline);
    aoTimedOut: Result := SRes(@SAiChatTimedOut);
    aoCancelled: Result := SRes(@SAiChatCancelled);
  else
    Result := SRes(@SAiChatInvalid);
  end;
end;

{ words as they are, no markup read in them }
function PlainBlocks(const AText: string; AColor: TColor): TArray<THtmlBlock>;
begin
  var Block := Default(THtmlBlock);
  Block.Kind := hbkPara;
  var Lines := AText.Replace(#13#10, #10).Replace(#13, #10).Replace(#9, '    ').Split([#10]);
  for var I := 0 to High(Lines) do
  begin
    var Run := Default(THtmlRun);
    if I > 0 then
    begin
      Run.LineBreak := True;
      Block.Runs := Block.Runs + [Run];
      Run.LineBreak := False;
    end;
    Run.Text := Lines[I];
    Run.Color := AColor;
    Block.Runs := Block.Runs + [Run];
  end;
  Result := [Block];
end;

function DroppedFiles(ADrop: HDROP): TArray<string>;
begin
  Result := nil;
  for var I := 0 to Integer(DragQueryFileW(ADrop, $FFFFFFFF, nil, 0)) - 1 do
  begin
    var Name: string;
    SetLength(Name, DragQueryFileW(ADrop, I, nil, 0));
    DragQueryFileW(ADrop, I, PWideChar(Name), Length(Name) + 1);
    Result := Result + [Name];
  end;
end;

{$REGION 'TAiChatView'}

constructor TAiChatView.TItem.Create(ASource: TAiMessage);
begin
  inherited Create;
  Source := ASource;
  Words := TList<THtmlWordHit>.Create;
  Links := TList<THtmlLinkHit>.Create;
end;

destructor TAiChatView.TItem.Destroy;
begin
  Links.Free;
  Words.Free;
  inherited;
end;

constructor TAiChatView.Create(AOwner: TComponent);
begin
  inherited;
  FChat := AOwner as TAiChat;
  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  ScrollBarVisible := sbvVertical;
  FMonoFont := 'Consolas';
  FItems := TObjectList<TItem>.Create;
  FAnchor.ItemNo := -1;
  FFocus.ItemNo := -1;
  FHotItemNo := -1;
  FCopiedItemNo := -1;
  FGoesToEnd := True;
  FPulse := TTimer.Create(Self);
  FPulse.Enabled := False;
  FPulse.Interval := PulseMs;
  FPulse.OnTimer := Pulse;
  FAutoScroll := TTimer.Create(Self);
  FAutoScroll.Enabled := False;
  FAutoScroll.Interval := 50;
  FAutoScroll.OnTimer := AutoScrollTick;
end;

destructor TAiChatView.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TAiChatView.CreateWnd;
begin
  inherited;
  DragAcceptFiles(Handle, not (csDesigning in ComponentState));
end;

procedure TAiChatView.WMDropFiles(var AMsg: TMessage);
begin
  var Drop := HDROP(AMsg.WParam);
  try
    FChat.AttachFiles(DroppedFiles(Drop));
  finally
    DragFinish(Drop);
  end;
end;

procedure TAiChatView.ThemeChanged;
begin
  inherited;
  { the colours are in the blocks }
  LayOutAgain;
end;

procedure TAiChatView.LayOutAgain;
begin
  if FItems = nil then
    Exit;
  for var Item in FItems do
    Item.IsLaidOut := False;
  Invalidate;
end;

procedure TAiChatView.Sync(AChange: TAiConversationChange);
begin
  var Talk := FChat.Conversation;
  case AChange of
    ccAdded:
      begin
        { the buttons under the last answer go }
        if FItems.Count > 0 then
          FItems.Last.IsLaidOut := False;
        FItems.Add(TItem.Create(Talk[Talk.Count - 1]));
        FGoesToEnd := True;
      end;
    ccText:
      FTextCame := True;
    ccEnded:
      FItems.Last.IsLaidOut := False;
    ccReplaced:
      begin
        SelectNone;
        FHotItemNo := -1;
        FCopiedItemNo := -1;
        FItems.Clear;
        for var I := 0 to Talk.Count - 1 do
          FItems.Add(TItem.Create(Talk[I]));
        FGoesToEnd := True;
      end;
  end;
  FPulse.Enabled := Talk.IsAnswering or (FCopiedItemNo >= 0);
  { a coming text is drawn by the pulse, however many pieces it comes in }
  if AChange <> ccText then
    Invalidate;
end;

procedure TAiChatView.Pulse(ASender: TObject);
begin
  Inc(FPulseNo);
  if (FCopiedItemNo >= 0) and (GetTickCount64 - FCopiedAt > CopiedMs) then
  begin
    FCopiedItemNo := -1;
    Invalidate;
  end;

  var IsAnswering := FChat.Conversation.IsAnswering;
  if IsAnswering and FTextCame then
  begin
    FTextCame := False;
    FItems.Last.IsLaidOut := False;
    Invalidate;
  end
  else if IsAnswering and (FItems.Last.Source.Text = '') and (FPulseNo mod 4 = 0) then
    { the dots move }
    Invalidate;
  FPulse.Enabled := IsAnswering or (FCopiedItemNo >= 0);
end;

function TAiChatView.Colors: THtmlDocColors;
begin
  Result.Text := Theme('text');
  Result.Secondary := Theme('text.secondary');
  Result.Link := Theme('text.link');
  Result.Code := Theme('text');
  Result.CodeBg := Theme('bg').SubtleContrast;
  Result.QuoteBar := Theme('border');
  Result.Rule := Theme('border');
end;

{ the whole of an item from its top; nothing is drawn }
procedure TAiChatView.LayOutItem(AItem: TItem; const AView: TRect; AIsLast: Boolean);

  function HeightOf(const ABlocks: TArray<THtmlBlock>; ALeft, ARight: Integer): Integer;
  begin
    Result := THtmlRenderer.RenderDoc(D2D, ABlocks, Rect(ALeft, 0, ARight, MaxInt div 2), 0, Font.Name, Font.Size, FMonoFont,
      Colors, True, nil, 0, 0);
  end;

  { as wide as its longest line, added up as the renderer does }
  function WidthOf(const ABlock: THtmlBlock): Integer;
  begin
    D2D.SetFont(Font.Name, Font.Size);
    var Space := D2D.TextWidth(' ');
    Result := 0;
    for var Run in ABlock.Runs do
    begin
      var Line := 0;
      var Words := Run.Text.Split([' ']);
      for var I := 0 to High(Words) do
        Line := Line + (if I > 0 then Space else 0) + (if Words[I] <> '' then D2D.TextWidth(Words[I]) else 0);
      Result := Max(Result, Line);
    end;
  end;

  procedure AddSpot(AAction: TAiChatAction; ALeft, ATop, ASegmentNo: Integer);
  begin
    var Spot: TActionSpot;
    Spot.Action := AAction;
    Spot.Rect := Rect(ALeft, ATop, ALeft + Sc(SpotSize), ATop + Sc(SpotSize));
    Spot.SegmentNo := ASegmentNo;
    AItem.Spots := AItem.Spots + [Spot];
  end;

begin
  var Source := AItem.Source;
  AItem.IsLaidOut := True;
  AItem.HasHits := False;
  AItem.Words.Clear;
  AItem.Links.Clear;
  AItem.Segments := nil;
  AItem.Spots := nil;
  AItem.FileRects := nil;
  AItem.Note := nil;
  AItem.NoteDetail := nil;
  AItem.BubbleRect := TRect.Empty;

  { the column the messages stand in: in the middle of a wide view }
  var Column := Min(AView.Width - EffectiveScrollBarWidth - Sc(ViewMargin) * 2, Sc(WidestText));
  var Left := AView.Left + Max(Sc(ViewMargin), (AView.Width - Column) div 2);
  var Right := Left + Max(Column, Sc(60));
  var Y := 0;

  if not Source.FromModel then
  begin
    for var Attachment in Source.Attachments do
    begin
      var FileRect: TRect;
      if Attachment.Part.Kind = apPicture then
        FileRect := Rect(Right - Sc(PictureSize), Y, Right, Y + Sc(PictureSize))
      else
      begin
        D2D.SetFont(Font.Name, Font.Size);
        var Wide := Min(D2D.TextWidth(Attachment.Name) + Sc(IconSize + 30), Right - Left);
        FileRect := Rect(Right - Wide, Y, Right, Y + Sc(FileHeight));
      end;
      AItem.FileRects := AItem.FileRects + [FileRect];
      Y := FileRect.Bottom + Sc(FileGap);
    end;

    if Trim(Source.Text) <> '' then
    begin
      var Segment := Default(TSegment);
      Segment.Blocks := PlainBlocks(Source.Text.TrimRight, Colors.Text);
      var Wide := Min(WidthOf(Segment.Blocks[0]), (Right - Left) * 4 div 5 - Sc(BubblePadX) * 2);
      AItem.TextRect := Rect(Right - Sc(BubblePadX) - Wide, 0, Right - Sc(BubblePadX), 0);
      Segment.Top := Y + Sc(BubblePadY);
      Segment.Height := HeightOf(Segment.Blocks, AItem.TextRect.Left, AItem.TextRect.Right);
      AItem.Segments := [Segment];
      AItem.BubbleRect := Rect(AItem.TextRect.Left - Sc(BubblePadX), Y, Right, Segment.Top + Segment.Height + Sc(BubblePadY));
      Y := AItem.BubbleRect.Bottom;
    end
    else if AItem.FileRects <> nil then
      Y := Y - Sc(FileGap);
    AItem.Height := Y;
    Exit;
  end;

  AItem.TextRect := Rect(Left, 0, Right, 0);
  var Blocks := HtmlParseDoc(MarkdownPageToHtml(Source.Text), Colors);
  var I := 0;
  while I <= High(Blocks) do
  begin
    var Segment := Default(TSegment);
    Segment.IsCode := Blocks[I].Kind = hbkCode;
    repeat
      Segment.Blocks := Segment.Blocks + [Blocks[I]];
      Inc(I);
    until Segment.IsCode or (I > High(Blocks)) or (Blocks[I].Kind = hbkCode);

    if AItem.Segments <> nil then
      Y := Y + Sc(SegmentGap);
    Segment.Top := Y;
    Segment.Height := HeightOf(Segment.Blocks, Left, Right);
    Y := Y + Segment.Height;
    AItem.Segments := AItem.Segments + [Segment];
    if Segment.IsCode then
      AddSpot(caCopyCode, Right - Sc(SpotSize + 4), Segment.Top + Sc(4), High(AItem.Segments));
  end;

  if Source.IsAnswering then
  begin
    { the dots }
    if AItem.Segments = nil then
      Y := Sc(24);
    AItem.Height := Y;
    Exit;
  end;

  if Source.Outcome <> aoDone then
  begin
    if AItem.Segments <> nil then
      Y := Y + Sc(SegmentGap);
    AItem.NoteTop := Y;
    AItem.Note := PlainBlocks(OutcomeText(Source),
      if Source.Outcome in [aoCancelled, aoTruncated] then Theme('text.secondary') else Theme('status.danger'));
    Y := Y + HeightOf(AItem.Note, Left, Right);
    if (Trim(Source.ProblemText) <> '') and not (Source.Outcome in [aoCancelled, aoTruncated]) then
    begin
      AItem.NoteDetail := PlainBlocks(Source.ProblemText.Trim, Theme('text.secondary'));
      Y := Y + HeightOf(AItem.NoteDetail, Left, Right);
    end;
  end;

  var SpotLeft := Left - Sc((SpotSize - IconSize) div 2);
  Y := Y + Sc(4);
  var SpotsBefore := Length(AItem.Spots);
  if Trim(Source.Text) <> '' then
  begin
    AddSpot(caCopyMessage, SpotLeft, Y, -1);
    SpotLeft := SpotLeft + Sc(SpotSize + 4);
  end;
  if AIsLast and FChat.Conversation.CanAskAgain then
    AddSpot(caAskAgain, SpotLeft, Y, -1);
  if Length(AItem.Spots) > SpotsBefore then
    Y := Y + Sc(SpotSize);
  AItem.Height := Y;
end;

procedure TAiChatView.LayOut(const AView: TRect);
begin
  if FLaidOutWidth <> AView.Width then
  begin
    FLaidOutWidth := AView.Width;
    for var Item in FItems do
      Item.IsLaidOut := False;
  end;

  var WasAtEnd := FGoesToEnd or (ScrollTop >= MaxScrollTop - Sc(8));
  var Y := Sc(ViewMargin);
  for var I := 0 to FItems.Count - 1 do
  begin
    var Item := FItems[I];
    if not Item.IsLaidOut then
      LayOutItem(Item, AView, I = FItems.Count - 1);
    Item.Top := Y;
    Y := Y + Item.Height + Sc(if I < FItems.Count - 1 then MessageGap else ViewMargin);
  end;

  if Y <> ContentHeight then
    SetContentSize(AView.Width, Y);
  { the end stays in sight while an answer grows, unless the user went up to read }
  if WasAtEnd and (ScrollTop <> MaxScrollTop) then
    ScrollTop := MaxScrollTop;
  FGoesToEnd := False;
end;

procedure TAiChatView.CollectHits(AItem: TItem);
begin
  AItem.Words.Clear;
  AItem.Links.Clear;
  for var Segment in AItem.Segments do
    THtmlRenderer.RenderDoc(D2D, Segment.Blocks,
      Rect(AItem.TextRect.Left, Segment.Top, AItem.TextRect.Right, Segment.Top + Segment.Height), 0, Font.Name, Font.Size,
      FMonoFont, Colors, False, nil, 0, 0, AItem.Links, AItem.Words, True);
  AItem.HasHits := True;
end;

procedure TAiChatView.DrawItem(AItemNo: Integer; const AView: TRect);

  procedure DrawBlocks(const ABlocks: TArray<THtmlBlock>; ATop: Integer);
  begin
    { the renderer draws what falls into the view }
    THtmlRenderer.RenderDoc(D2D, ABlocks, Rect(FItems[AItemNo].TextRect.Left, AView.Top, FItems[AItemNo].TextRect.Right,
      AView.Bottom), AView.Top - ATop, Font.Name, Font.Size, FMonoFont, Colors, False, nil, 0, 0);
  end;

begin
  var Item := FItems[AItemNo];
  var Top := AView.Top + Item.Top - ScrollTop;

  var Attachments := Item.Source.Attachments;
  if Length(Item.Pictures) <> Length(Attachments) then
    SetLength(Item.Pictures, Length(Attachments));
  for var I := 0 to High(Item.FileRects) do
  begin
    var FileRect := Item.FileRects[I];
    FileRect.Offset(0, Top);
    if Attachments[I].Part.Kind = apPicture then
    begin
      if Item.Pictures[I] = nil then
        Item.Pictures[I] := D2D.CreateBitmapFromBytes(Attachments[I].Part.Data);
      if Item.Pictures[I] = nil then
        Continue;
      var Size := D2D.BitmapSize(Item.Pictures[I]);
      var Scale := Min(1, Min(FileRect.Width / Max(1, Size.cx), FileRect.Height / Max(1, Size.cy)));
      D2D.DrawBitmap(Item.Pictures[I], Rect(FileRect.Right - Round(Size.cx * Scale), FileRect.Bottom - Round(Size.cy * Scale),
        FileRect.Right, FileRect.Bottom));
    end
    else
    begin
      D2D.FillRoundRect(FileRect, Sc(6), Colors.CodeBg);
      var Icon := SvgIcons.Get('file');
      if Icon <> nil then
        Icon.Draw(D2D, FileRect.Left + Sc(8), FileRect.Top + (FileRect.Height - Sc(IconSize)) div 2, Sc(IconSize), Colors.Secondary);
      D2D.SetFont(Font.Name, Font.Size);
      D2D.DrawTextRect(Rect(FileRect.Left + Sc(IconSize + 12), FileRect.Top, FileRect.Right - Sc(4), FileRect.Bottom),
        Attachments[I].Name, taLeftJustify, Colors.Text);
    end;
  end;

  if not Item.BubbleRect.IsEmpty then
  begin
    var Bubble := Item.BubbleRect;
    Bubble.Offset(0, Top);
    D2D.FillRoundRect(Bubble, Sc(12), Theme('accent.subtle'));
  end;

  for var Segment in Item.Segments do
    if (Top + Segment.Top < AView.Bottom) and (Top + Segment.Top + Segment.Height > AView.Top) then
      DrawBlocks(Segment.Blocks, Top + Segment.Top);

  if Item.Source.IsAnswering and (Item.Segments = nil) then
    for var I := 0 to 2 do
      D2D.FillCircle(Item.TextRect.Left + Sc(6 + I * 12), Top + Sc(12), Sc(3), Colors.Secondary,
        if (FPulseNo div 4) mod 3 = I then 1.0 else 0.35);

  if Item.Note <> nil then
  begin
    DrawBlocks(Item.Note, Top + Item.NoteTop);
    if Item.NoteDetail <> nil then
    begin
      D2D.SetFont(Font.Name, Font.Size);
      DrawBlocks(Item.NoteDetail, Top + Item.NoteTop + THtmlRenderer.RenderDoc(D2D, Item.Note,
        Rect(Item.TextRect.Left, 0, Item.TextRect.Right, MaxInt div 2), 0, Font.Name, Font.Size, FMonoFont, Colors, True, nil, 0, 0));
    end;
  end;

  DrawSelection(AItemNo, AView);

  for var I := 0 to High(Item.Spots) do
  begin
    var Spot := Item.Spots[I];
    var SpotRect := Spot.Rect;
    SpotRect.Offset(0, Top);
    if Spot.Action = caCopyCode then
      D2D.FillRoundRect(SpotRect, Sc(4), Colors.CodeBg);
    if (AItemNo = FHotItemNo) and (I = FHotSpotNo) then
      D2D.FillRoundRect(SpotRect, Sc(4), Colors.Text, 0.10);
    var IsCopied := (AItemNo = FCopiedItemNo) and (I = FCopiedSpotNo);
    var Icon := SvgIcons.Get(if IsCopied then 'check' else if Spot.Action = caAskAgain then 'refresh' else 'copy');
    if Icon <> nil then
      Icon.Draw(D2D, SpotRect.Left + (SpotRect.Width - Sc(IconSize)) div 2, SpotRect.Top + (SpotRect.Height - Sc(IconSize)) div 2,
        Sc(IconSize), if IsCopied then Theme('accent') else Colors.Secondary);
  end;
end;

procedure TAiChatView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(ParentBgColor);
  StyleFillBox(ClientRect, ResolvedStyle(ssNormal), Theme('bg'));

  var IsNewDevice := D2D.DeviceGeneration <> FLastDeviceGen;
  FLastDeviceGen := D2D.DeviceGeneration;

  var View := ContentRect;
  LayOut(View);
  for var I := 0 to FItems.Count - 1 do
  begin
    var Item := FItems[I];
    if IsNewDevice then
      Item.Pictures := nil;
    var Top := View.Top + Item.Top - ScrollTop;
    if (Top < View.Bottom) and (Top + Item.Height > View.Top) then
      DrawItem(I, View)
    else
      { a photo is large once unpacked: only those in sight are kept }
      Item.Pictures := nil;
  end;
  PaintScrollBars(D2D);
end;

procedure TAiChatView.NeedHits(AFrom, ATo: Integer);
begin
  var First := Max(0, Min(AFrom, ATo));
  var Last := Min(Max(AFrom, ATo), FItems.Count - 1);
  var IsMissing := False;
  for var I := First to Last do
    IsMissing := IsMissing or not (FItems[I].HasHits and FItems[I].IsLaidOut);
  if not IsMissing or not HandleAllocated then
    Exit;

  { readies the canvas for measuring, as a paint would }
  MeasureTextWidth('0');
  LayOut(ContentRect);
  for var I := First to Last do
    if not FItems[I].HasHits then
      CollectHits(FItems[I]);
end;

function TAiChatView.PlaceAt(AX, AY: Integer; out APlace: TPlace): Boolean;
begin
  APlace := Default(TPlace);
  APlace.ItemNo := -1;
  Result := False;
  var Y := AY - ContentRect.Top + ScrollTop;

  { the nearest message with words }
  var Nearest := MaxInt;
  for var I := 0 to FItems.Count - 1 do
  begin
    var Item := FItems[I];
    if Item.Segments = nil then
      Continue;
    var Away := Max(0, Max(Item.Top - Y, Y - (Item.Top + Item.Height)));
    if Away < Nearest then
    begin
      Nearest := Away;
      APlace.ItemNo := I;
    end;
  end;
  if APlace.ItemNo < 0 then
    Exit;

  NeedHits(APlace.ItemNo, APlace.ItemNo);
  var Item := FItems[APlace.ItemNo];
  Y := Y - Item.Top;
  var NearestX := MaxInt;
  Nearest := MaxInt;
  for var I := 0 to Item.Words.Count - 1 do
  begin
    var Word := Item.Words[I];
    var Away := Max(0, Max(Word.Rect.Top - Y, Y - Word.Rect.Bottom + 1));
    var AwayX := Max(0, Max(Word.Rect.Left - AX, AX - Word.Rect.Right));
    if (Away > Nearest) or ((Away = Nearest) and (AwayX >= NearestX)) then
      Continue;

    Nearest := Away;
    NearestX := AwayX;
    Result := True;
    APlace.WordNo := I;
    { past the middle of a letter is behind it }
    APlace.Caret := 0;
    var Before := Word.Rect.Left;
    for var Stop in Word.Stops do
    begin
      if AX < (Before + Stop) div 2 then
        Break;
      Inc(APlace.Caret);
      Before := Stop;
    end;
  end;
end;

function TAiChatView.SelectionOrdered(out AFrom, ATo: TPlace): Boolean;

  function IsAfter(const ALeft, ARight: TPlace): Boolean;
  begin
    if ALeft.ItemNo <> ARight.ItemNo then
      Exit(ALeft.ItemNo > ARight.ItemNo);
    if ALeft.WordNo <> ARight.WordNo then
      Exit(ALeft.WordNo > ARight.WordNo);
    Result := ALeft.Caret > ARight.Caret;
  end;

begin
  AFrom := FAnchor;
  ATo := FFocus;
  if IsAfter(AFrom, ATo) then
  begin
    AFrom := FFocus;
    ATo := FAnchor;
  end;
  Result := (AFrom.ItemNo >= 0) and IsAfter(ATo, AFrom);
end;

procedure TAiChatView.DrawSelection(AItemNo: Integer; const AView: TRect);
begin
  var First, Last: TPlace;
  if not SelectionOrdered(First, Last) or (AItemNo < First.ItemNo) or (AItemNo > Last.ItemNo) then
    Exit;

  var Item := FItems[AItemNo];
  var Top := AView.Top + Item.Top - ScrollTop;
  var FromWord := if AItemNo = First.ItemNo then First.WordNo else 0;
  var ToWord := Min(if AItemNo = Last.ItemNo then Last.WordNo else MaxInt, Item.Words.Count - 1);
  var I := FromWord;
  while I <= ToWord do
  begin
    { a line at once: word by word the spaces would stay white }
    var LineTop := Item.Words[I].Rect.Top;
    var LineRect := Item.Words[I].Rect;
    LineRect.Right := LineRect.Left;
    while (I <= ToWord) and (Item.Words[I].Rect.Top = LineTop) do
    begin
      var Word := Item.Words[I];
      var Left := Word.Rect.Left;
      var Right := Word.Rect.Right;
      if (AItemNo = First.ItemNo) and (I = First.WordNo) and (First.Caret > 0) then
        Left := Word.Stops[Min(First.Caret, Length(Word.Stops)) - 1];
      if (AItemNo = Last.ItemNo) and (I = Last.WordNo) then
        Right := if Last.Caret > 0 then Word.Stops[Min(Last.Caret, Length(Word.Stops)) - 1] else Word.Rect.Left;
      if I = FromWord then
        LineRect.Left := Left;
      { the next cell of a table begins further left when it is lower, never on the same line }
      LineRect.Left := Min(LineRect.Left, Left);
      LineRect.Right := Max(LineRect.Right, Right);
      LineRect.Bottom := Max(LineRect.Bottom, Word.Rect.Bottom);
      Inc(I);
    end;
    LineRect.Offset(0, Top);
    if (LineRect.Right > LineRect.Left) and (LineRect.Bottom > AView.Top) and (LineRect.Top < AView.Bottom) then
      D2D.FillRect(LineRect, Theme('accent'), if Focused then 0.28 else 0.13);
  end;
end;

function TAiChatView.SelectedText: string;
begin
  Result := '';
  var First, Last: TPlace;
  if not SelectionOrdered(First, Last) then
    Exit;

  NeedHits(First.ItemNo, Last.ItemNo);
  var Text := autofree TStringBuilder.Create;
  for var ItemNo := First.ItemNo to Last.ItemNo do
  begin
    var Words := FItems[ItemNo].Words;
    var IsFirstWord := True;
    var LineTop := 0;
    for var I := (if ItemNo = First.ItemNo then First.WordNo else 0) to
      Min(if ItemNo = Last.ItemNo then Last.WordNo else MaxInt, Words.Count - 1) do
    begin
      var Word := Words[I];
      var FromCaret := if (ItemNo = First.ItemNo) and (I = First.WordNo) then First.Caret else 0;
      var ToCaret := if (ItemNo = Last.ItemNo) and (I = Last.WordNo) then Last.Caret else Length(Word.Text);
      if (ToCaret <= FromCaret) and (Word.Text <> '') then
        Continue;

      if IsFirstWord then
      begin
        if Text.Length > 0 then
          Text.AppendLine.AppendLine;
      end
      else if Word.Joined then
        { goes on without a space, on the next line too }
      else if Word.Rect.Top <> LineTop then
        Text.AppendLine
      else
        Text.Append(' ');
      Text.Append(Copy(Word.Text, FromCaret + 1, ToCaret - FromCaret));
      IsFirstWord := False;
      LineTop := Word.Rect.Top;
    end;
  end;
  Result := Text.ToString;
end;

procedure TAiChatView.SelectNone;
begin
  FAnchor.ItemNo := -1;
  FFocus.ItemNo := -1;
  FIsSelecting := False;
  Invalidate;
end;

function TAiChatView.SpotAt(AX, AY: Integer; out AItemNo, ASpotNo: Integer): Boolean;
begin
  AItemNo := -1;
  ASpotNo := -1;
  var Y := AY - ContentRect.Top + ScrollTop;
  for var I := 0 to FItems.Count - 1 do
    for var J := 0 to High(FItems[I].Spots) do
      if FItems[I].Spots[J].Rect.Contains(Point(AX, Y - FItems[I].Top)) then
      begin
        AItemNo := I;
        ASpotNo := J;
        Exit(True);
      end;
  Result := False;
end;

function TAiChatView.LinkAt(AX, AY: Integer): string;
begin
  Result := '';
  var Y := AY - ContentRect.Top + ScrollTop;
  for var I := 0 to FItems.Count - 1 do
  begin
    var Item := FItems[I];
    if not Item.Source.FromModel or (Y < Item.Top) or (Y >= Item.Top + Item.Height) then
      Continue;
    NeedHits(I, I);
    for var Link in Item.Links do
      if Link.Rect.Contains(Point(AX, Y - Item.Top)) then
        Exit(Link.Href);
  end;
end;

{ an answer's link is the model's word, not the program's: nothing that would start a program or a file }
procedure TAiChatView.OpenLink(const AHref: string);
begin
  var IsDone := False;
  FChat.DoLinkClick(AHref, IsDone);
  if not IsDone and (AHref.StartsWith('https://', True) or AHref.StartsWith('http://', True) or AHref.StartsWith('mailto:', True)) then
    ShellOpen(AHref);
end;

procedure TAiChatView.RunSpot(AItemNo, ASpotNo: Integer);
begin
  var Item := FItems[AItemNo];
  var Spot := Item.Spots[ASpotNo];
  if Spot.Action = caAskAgain then
  begin
    FChat.Conversation.AskAgain;
    Exit;
  end;

  Clipboard.AsText := if Spot.Action = caCopyCode then
    string.Join(#13#10, Item.Segments[Spot.SegmentNo].Blocks[0].CodeLines) else Item.Source.Text.Replace(#13, '').Replace(#10, #13#10);
  FCopiedItemNo := AItemNo;
  FCopiedSpotNo := ASpotNo;
  FCopiedAt := GetTickCount64;
  FPulse.Enabled := True;
  Invalidate;
end;

procedure TAiChatView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if (AButton <> mbLeft) or IsScrollBarHit(AX, AY) then
    Exit;
  if CanFocus and not Focused then
    SetFocus;

  var ItemNo, SpotNo: Integer;
  if SpotAt(AX, AY, ItemNo, SpotNo) then
  begin
    RunSpot(ItemNo, SpotNo);
    Exit;
  end;
  var Href := LinkAt(AX, AY);
  if Href <> '' then
  begin
    OpenLink(Href);
    Exit;
  end;

  FIsSelecting := PlaceAt(AX, AY, FAnchor);
  FFocus := FAnchor;
  Invalidate;
end;

procedure TAiChatView.TrackSelection(AX, AY: Integer);
begin
  var Place: TPlace;
  if not PlaceAt(AX, AY, Place) or CompareMem(@Place, @FFocus, SizeOf(Place)) then
    Exit;
  FFocus := Place;
  NeedHits(FAnchor.ItemNo, FFocus.ItemNo);
  Invalidate;
end;

procedure TAiChatView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FIsSelecting then
  begin
    TrackSelection(AX, AY);
    { goes on scrolling while the mouse rests outside }
    FAutoScroll.Enabled := (AY < 0) or (AY > ClientHeight);
    Exit;
  end;

  var ItemNo, SpotNo: Integer;
  var IsSpot := SpotAt(AX, AY, ItemNo, SpotNo) and not IsScrollBarHit(AX, AY);
  if (ItemNo <> FHotItemNo) or (SpotNo <> FHotSpotNo) then
  begin
    FHotItemNo := ItemNo;
    FHotSpotNo := SpotNo;
    if IsSpot then
      case FItems[ItemNo].Spots[SpotNo].Action of
        caCopyMessage: Hint := SRes(@SAiChatCopy);
        caCopyCode: Hint := SRes(@SAiChatCopyCode);
        caAskAgain: Hint := SRes(@SAiChatAskAgain);
      end
    else
      Hint := '';
    ShowHint := IsSpot;
    Invalidate;
  end;

  if IsSpot then
    Cursor := crHandPoint
  else if IsScrollBarHit(AX, AY) or IsScrollDragging then
    Cursor := crDefault
  else if LinkAt(AX, AY) <> '' then
    Cursor := crHandPoint
  else
    Cursor := if FItems.Count > 0 then crIBeam else crDefault;
end;

procedure TAiChatView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FIsSelecting := False;
  FAutoScroll.Enabled := False;
end;

procedure TAiChatView.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHotItemNo < 0 then
    Exit;
  FHotItemNo := -1;
  Invalidate;
end;

procedure TAiChatView.AutoScrollTick(ASender: TObject);
begin
  var Place := ScreenToClient(Mouse.CursorPos);
  var Outside := if Place.Y < 0 then Place.Y else Max(0, Place.Y - ClientHeight);
  if not FIsSelecting or (Outside = 0) then
  begin
    FAutoScroll.Enabled := False;
    Exit;
  end;
  ScrollTop := ScrollTop + EnsureRange(Outside, -Sc(60), Sc(60));
  TrackSelection(Place.X, EnsureRange(Place.Y, 0, ClientHeight - 1));
end;

procedure TAiChatView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;
  if AShift <> [ssCtrl] then
    Exit;
  case AKey of
    Ord('C'):
      begin
        EditCopy;
        AKey := 0;
      end;
    Ord('A'):
      begin
        EditSelectAll;
        AKey := 0;
      end;
  end;
end;

procedure TAiChatView.WMContextMenu(var AMsg: TWMContextMenu);
begin
  var Place := Point(AMsg.XPos, AMsg.YPos);
  { from the keyboard }
  if (AMsg.XPos = -1) and (AMsg.YPos = -1) then
    Place := ClientToScreen(Point(Sc(ViewMargin), Sc(ViewMargin)));

  var Menu := autofree TPopupMenu.Create(nil);
  Menu.AddItem(SRes(@SAiChatCopy),
    procedure(ASender: TObject)
    begin
      EditCopy;
    end, 'Ctrl+C', 'edit-copy').Enabled := CanCopy;
  Menu.AddItem(SRes(@SAiChatSelectAll),
    procedure(ASender: TObject)
    begin
      EditSelectAll;
    end, 'Ctrl+A', 'select-all').Enabled := CanSelectAll;
  Menu.Popup(Place.X, Place.Y);
  AMsg.Result := 1;
end;

function TAiChatView.CanCut: Boolean;
begin
  Result := False;
end;

function TAiChatView.CanCopy: Boolean;
begin
  var First, Last: TPlace;
  Result := SelectionOrdered(First, Last);
end;

function TAiChatView.CanPaste: Boolean;
begin
  Result := False;
end;

function TAiChatView.CanDelete: Boolean;
begin
  Result := False;
end;

function TAiChatView.CanSelectAll: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TAiChatView.EditCut;
begin
end;

procedure TAiChatView.EditCopy;
begin
  var Text := SelectedText;
  if Text <> '' then
    Clipboard.AsText := Text;
end;

procedure TAiChatView.EditPaste;
begin
end;

procedure TAiChatView.EditDelete;
begin
end;

procedure TAiChatView.EditSelectAll;
begin
  if FItems.Count = 0 then
    Exit;
  NeedHits(0, FItems.Count - 1);
  FAnchor := Default(TPlace);
  FFocus := Default(TPlace);
  FFocus.ItemNo := FItems.Count - 1;
  var Words := FItems.Last.Words;
  if Words.Count > 0 then
  begin
    FFocus.WordNo := Words.Count - 1;
    FFocus.Caret := Length(Words.Last.Text);
  end;
  Invalidate;
end;

function TAiChatView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TAiChatView.UIAName: string;
begin
  Result := SRes(@SAiChatMessages);
end;

function TAiChatView.UIAValue: string;
begin
  Result := '';
end;

function TAiChatView.UIAPatterns: TUIAPatterns;
begin
  Result := [upScroll];
end;

function TAiChatView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TAiChatView.UIAInvoke;
begin
end;

function TAiChatView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TAiChatView.UIAToggle;
begin
end;

function TAiChatView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TAiChatView.UIASetValue(const AValue: string);
begin
end;

const
  { an element's id: the message's number times this, and one more than the button's number in it }
  IdsOfAnItem = 1000;

{ a message is told as text, its buttons are pressed }
function TAiChatView.UIAElements: TUIAElements;
begin
  Result := nil;
  for var I := 0 to FItems.Count - 1 do
  begin
    var Item := FItems[I];
    var Top := ContentRect.Top + Item.Top - ScrollTop;
    var Element := Default(TUIAElement);
    Element.Id := I * IdsOfAnItem;
    Element.Role := urListItem;
    Element.Name := (if Item.Source.FromModel then SRes(@SAiChatModel) else SRes(@SAiChatUser)) + ': ' + Item.Source.Text;
    for var Attachment in Item.Source.Attachments do
      Element.Name := Element.Name + ' [' + Attachment.Name + ']';
    if Item.Source.FromModel and not Item.Source.IsAnswering and (Item.Source.Outcome <> aoDone) then
      Element.Name := Element.Name + ' ' + OutcomeText(Item.Source);
    Element.AutomationId := 'message' + IntToStr(I);
    Element.Bounds := Rect(0, Top, ClientWidth, Top + Item.Height);
    Element.Enabled := True;
    Element.Row := I;
    Element.Level := -1;
    Element.ParentId := -1;
    Result := Result + [Element];

    for var J := 0 to High(Item.Spots) do
    begin
      Element := Default(TUIAElement);
      Element.Id := I * IdsOfAnItem + J + 1;
      Element.Role := urButton;
      Element.Patterns := [upInvoke];
      case Item.Spots[J].Action of
        caCopyMessage: Element.Name := SRes(@SAiChatCopy);
        caCopyCode: Element.Name := SRes(@SAiChatCopyCode);
        caAskAgain: Element.Name := SRes(@SAiChatAskAgain);
      end;
      Element.Bounds := Item.Spots[J].Rect;
      Element.Bounds.Offset(0, Top);
      Element.Enabled := True;
      Element.Row := I;
      Element.Level := -1;
      Element.ParentId := -1;
      Result := Result + [Element];
    end;
  end;
end;

procedure TAiChatView.UIAElementInvoke(const AId: Integer);
begin
  var ItemNo := AId div IdsOfAnItem;
  var SpotNo := AId mod IdsOfAnItem - 1;
  if (SpotNo >= 0) and (ItemNo < FItems.Count) and (SpotNo <= High(FItems[ItemNo].Spots)) then
    RunSpot(ItemNo, SpotNo);
end;

procedure TAiChatView.UIAElementSelect(const AId: Integer);
begin
end;

procedure TAiChatView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
end;

function TAiChatView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TAiChatView.UIASelectSelf;
begin
end;

procedure TAiChatView.UIAElementToggle(const AId: Integer);
begin
end;

function TAiChatView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TAiChatView.UIARangeSetValue(const AValue: Double);
begin
end;

function TAiChatView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TAiChatView.UIAExpandSelf(const AExpand: Boolean);
begin
end;

{$ENDREGION}

{$REGION 'TAiChatInput, TAiChatFiles'}

constructor TAiChatInput.CreateFor(AChat: TAiChat);
begin
  inherited Create(AChat);
  FChat := AChat;
end;

procedure TAiChatInput.CreateWnd;
begin
  inherited;
  DragAcceptFiles(Handle, not (csDesigning in ComponentState));
end;

procedure TAiChatInput.WMDropFiles(var AMsg: TMessage);
begin
  var Drop := HDROP(AMsg.WParam);
  try
    FChat.AttachFiles(DroppedFiles(Drop));
  finally
    DragFinish(Drop);
  end;
end;

procedure TAiChatInput.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { while a Korean letter is being put together the key is VK_PROCESSKEY: that Enter only ends the letter }
  if (AKey = VK_RETURN) and (AShift = []) then
  begin
    AKey := 0;
    FChat.SendInput;
    Exit;
  end;
  if (AKey = Ord('V')) and (AShift = [ssCtrl]) and FChat.PasteFiles then
  begin
    AKey := 0;
    Exit;
  end;
  inherited;
end;

function TAiChatInput.WantedHeight(AMostLines: Integer): Integer;
begin
  var Around := Height - ScrollViewportRect.Height;
  Result := EnsureRange(RowCount, 1, AMostLines) * LineHeight + Around + Sc(8);
end;

constructor TAiChatFiles.CreateFor(AChat: TAiChat);
begin
  inherited Create(AChat);
  FChat := AChat;
  FHotNo := PartNone;
  Transparent := True;
end;

function TAiChatFiles.RectOf(AFileNo: Integer): TRect;
begin
  var Left := 0;
  for var I := 0 to AFileNo do
  begin
    var Wide := Min(MeasureTextWidth(FChat.Files[I].Name) + Sc(IconSize + 26), Sc(220));
    Result := Rect(Left, 0, Left + Wide, Sc(FileHeight));
    Left := Left + Wide + Sc(FileGap);
  end;
end;

procedure TAiChatFiles.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(ParentBgColor);
  for var I := 0 to High(FChat.Files) do
  begin
    var FileRect := RectOf(I);
    D2D.FillRoundRect(FileRect, Sc(6), Theme('accent.subtle'));
    if I = FHotNo then
      D2D.FillRoundRect(FileRect, Sc(6), Theme('text'), 0.10);
    D2D.SetFont(Font.Name, Font.Size);
    D2D.DrawTextRect(Rect(FileRect.Left + Sc(6), FileRect.Top, FileRect.Right - Sc(IconSize + 8), FileRect.Bottom),
      FChat.Files[I].Name, taLeftJustify, Theme('text'));
    var Icon := SvgIcons.Get('close');
    if Icon <> nil then
      Icon.Draw(D2D, FileRect.Right - Sc(IconSize + 6), FileRect.Top + (FileRect.Height - Sc(IconSize)) div 2, Sc(IconSize),
        Theme('text.secondary'));
  end;
end;

procedure TAiChatFiles.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  for var I := 0 to High(FChat.Files) do
    if (AButton = mbLeft) and RectOf(I).Contains(Point(AX, AY)) then
    begin
      FHotNo := PartNone;
      FChat.RemoveFile(I);
      Exit;
    end;
end;

procedure TAiChatFiles.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  var HotNo := PartNone;
  for var I := 0 to High(FChat.Files) do
    if RectOf(I).Contains(Point(AX, AY)) then
      HotNo := I;
  if HotNo = FHotNo then
    Exit;
  FHotNo := HotNo;
  Hint := if HotNo >= 0 then Format(SRes(@SAiChatRemoveFile), [FChat.Files[HotNo].Name]) else '';
  ShowHint := HotNo >= 0;
  Invalidate;
end;

procedure TAiChatFiles.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  FHotNo := PartNone;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TAiChat'}

function TAiChat.AutomationKind: Vcl.Base.Controls.TAutomationKind;
begin
  Result := akPane;
end;

constructor TAiChat.Create(AOwner: TComponent);
begin
  inherited;
  FConversation := TAiConversation.Create;
  FConversation.OnChange := ConversationChanged;
  FAllowsFiles := True;

  FView := TAiChatView.Create(Self);
  FView.Parent := Self;
  FFilesBar := TAiChatFiles.CreateFor(Self);
  FFilesBar.Visible := False;
  FFilesBar.Parent := Self;
  FAttachButton := TButton.Create(Self);
  FAttachButton.Display := bdIcon;
  FAttachButton.IconName := 'add';
  FAttachButton.Variant := bvGhost;
  FAttachButton.ShowHint := True;
  FAttachButton.OnClick := AttachClicked;
  FAttachButton.Parent := Self;
  FInput := TAiChatInput.CreateFor(Self);
  FInput.ScrollBars := ssVertical;
  FInput.OnChange := InputChanged;
  FInput.Parent := Self;
  FSendButton := TButton.Create(Self);
  FSendButton.Display := bdIcon;
  FSendButton.Variant := bvPrimary;
  FSendButton.ShowHint := True;
  FSendButton.OnClick := SendClicked;
  FSendButton.Parent := Self;
  ApplyLanguage;

  Width := 420;
  Height := 480;
end;

destructor TAiChat.Destroy;
begin
  { its end is told to nobody }
  FConversation.OnChange := nil;
  FreeAndNil(FConversation);
  inherited;
end;

procedure TAiChat.CreateWnd;
begin
  inherited;
  Arrange;
end;

procedure TAiChat.ApplyLanguage;
begin
  inherited;
  if FSendButton = nil then
    Exit;
  FAttachButton.Hint := SRes(@SAiChatAttach);
  UpdateButtons;
  FView.LayOutAgain;
end;

procedure TAiChat.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(PaintedBgColor);
end;

{ the buttons' corners stand on it }
function TAiChat.PaintedBgColor: TColor;
begin
  Result := Theme('bg');
end;

procedure TAiChat.Resize;
begin
  inherited;
  Arrange;
end;

procedure TAiChat.Arrange;
begin
  { the input's rows depend on its width: twice at most }
  if FIsArranging or not HandleAllocated or (FSendButton = nil) then
    Exit;
  FIsArranging := True;
  try
    var Gap := Sc(InputGap);
    var Side := Sc(ButtonSize);
    var InputLeft := if FAllowsFiles then Gap * 2 + Side else Gap;
    var InputWidth := Max(Sc(40), ClientWidth - InputLeft - Side - Gap * 2);
    if FInput.Width <> InputWidth then
      FInput.Width := InputWidth;
    var InputHeight := Min(Max(FInput.WantedHeight(MostInputLines), Side), Max(Side, ClientHeight div 2));

    var Bottom := ClientHeight - Gap;
    FInput.SetBounds(InputLeft, Bottom - InputHeight, InputWidth, InputHeight);
    FSendButton.SetBounds(ClientWidth - Gap - Side, Bottom - Side, Side, Side);
    FAttachButton.Visible := FAllowsFiles;
    FAttachButton.SetBounds(Gap, Bottom - Side, Side, Side);
    Bottom := Bottom - InputHeight - Gap;

    FFilesBar.Visible := FFiles <> nil;
    if FFiles <> nil then
    begin
      FFilesBar.SetBounds(InputLeft, Bottom - Sc(FileHeight), InputWidth, Sc(FileHeight));
      Bottom := Bottom - Sc(FileHeight) - Gap;
    end;
    FView.SetBounds(0, 0, ClientWidth, Max(0, Bottom));
  finally
    FIsArranging := False;
  end;
end;

procedure TAiChat.UpdateButtons;
begin
  var IsAnswering := FConversation.IsAnswering;
  FSendButton.IconName := if IsAnswering then 'stop' else 'arrow-up';
  FSendButton.Hint := if IsAnswering then SRes(@SAiChatStop) else SRes(@SAiChatSend);
  FSendButton.Enabled := IsAnswering or ((Provider <> nil) and ((Trim(FInput.Text) <> '') or (FFiles <> nil)));
end;

procedure TAiChat.SetFocus;
begin
  if FInput.CanFocus then
    FInput.SetFocus
  else
    inherited;
end;

procedure TAiChat.InputChanged(ASender: TObject);
begin
  UpdateButtons;
  Arrange;
end;

procedure TAiChat.ConversationChanged(ASender: TObject; AChange: TAiConversationChange);
begin
  FView.Sync(AChange);
  if AChange = ccText then
    Exit;
  UpdateButtons;
  if (AChange = ccEnded) and Assigned(FOnAnswer) then
    FOnAnswer(Self, FConversation[FConversation.Count - 1]);
end;

procedure TAiChat.SendClicked(ASender: TObject);
begin
  if FConversation.IsAnswering then
    FConversation.Cancel
  else
    SendInput;
  SetFocus;
end;

{ what is written stays while an answer is still coming }
procedure TAiChat.SendInput;
begin
  if FConversation.IsAnswering or (Provider = nil) or ((Trim(FInput.Text) = '') and (FFiles = nil)) then
    Exit;

  { a question OnSend forbids stays in the input }
  if TrySend(FInput.Text.Trim) then
    FInput.Clear;
end;

procedure TAiChat.Send(const AText: string);
begin
  TrySend(AText);
end;

function TAiChat.TrySend(const AText: string): Boolean;
begin
  var Text := AText;
  var IsAllowed := True;
  if Assigned(FOnSend) then
    FOnSend(Self, Text, IsAllowed);
  if not IsAllowed then
    Exit(False);

  var Sent := FFiles;
  FConversation.Ask(Text, Sent);
  ClearFiles;
  Result := True;
end;

procedure TAiChat.Attach(const AAttachment: TAiAttachment);
begin
  FFiles := FFiles + [AAttachment];
  FFilesBar.Invalidate;
  UpdateButtons;
  Arrange;
end;

procedure TAiChat.ClearFiles;
begin
  FFiles := nil;
  UpdateButtons;
  Arrange;
end;

procedure TAiChat.RemoveFile(AFileNo: Integer);
begin
  Delete(FFiles, AFileNo, 1);
  FFilesBar.Invalidate;
  UpdateButtons;
  Arrange;
end;

procedure TAiChat.AttachFiles(const AFileNames: TArray<string>);
begin
  if not FAllowsFiles then
    Exit;
  for var FileName in AFileNames do
    try
      Attach(TAiAttachment.OfFile(FileName));
    except
      on EAiRequest do
        ShowMessage(Format(SRes(@SAiChatFileProblem), [ExtractFileName(FileName)]));
      { gone, or open elsewhere }
      on E: EStreamError do
        ShowMessage(E.Message);
    end;
end;

procedure TAiChat.AttachClicked(ASender: TObject);
begin
  var Dialog := autofree TOpenDialog.Create(nil);
  Dialog.Filter := SRes(@SAiChatFilter);
  Dialog.Options := Dialog.Options + [ofAllowMultiSelect, ofFileMustExist];
  if Dialog.Execute then
    AttachFiles(Dialog.Files.ToStringArray);
  SetFocus;
end;

{ a picture or files on the clipboard; a text is the input's own }
function TAiChat.PasteFiles: Boolean;
begin
  Result := False;
  if not FAllowsFiles or Clipboard.HasFormat(CF_UNICODETEXT) then
    Exit;

  if Clipboard.HasFormat(CF_HDROP) then
  begin
    Clipboard.Open;
    var Names: TArray<string>;
    try
      Names := DroppedFiles(HDROP(Clipboard.GetAsHandle(CF_HDROP)));
    finally
      Clipboard.Close;
    end;
    AttachFiles(Names);
    Exit(True);
  end;

  if not Clipboard.HasFormat(CF_DIB) then
    Exit;
  var Bitmap := autofree TBitmap.Create;
  Bitmap.Assign(Clipboard);
  { the fourth byte of a screen shot is often zero: the picture would be seen through }
  Bitmap.PixelFormat := pf24bit;
  var Stream := autofree TBytesStream.Create;
  if not TWic.SaveToStream(Bitmap, Stream) then
    Exit;
  Attach(TAiAttachment.OfBytes(FormatDateTime('hhnnss', Now) + '.png', Copy(Stream.Bytes, 0, Stream.Size)));
  Result := True;
end;

procedure TAiChat.DoLinkClick(const AHref: string; var ADone: Boolean);
begin
  if Assigned(FOnLinkClick) then
    FOnLinkClick(Self, AHref, ADone);
end;

function TAiChat.GetProvider: IAiProvider;
begin
  Result := FConversation.Provider;
end;

procedure TAiChat.SetProvider(const AValue: IAiProvider);
begin
  FConversation.Provider := AValue;
  UpdateButtons;
  { whether the last question can be asked again }
  FView.LayOutAgain;
end;

procedure TAiChat.SetAllowsFiles(AValue: Boolean);
begin
  if FAllowsFiles = AValue then
    Exit;
  FAllowsFiles := AValue;
  if not AValue then
    FFiles := nil;
  UpdateButtons;
  Arrange;
end;

function TAiChat.GetEffort: TAiEffort;
begin
  Result := FConversation.Effort;
end;

procedure TAiChat.SetEffort(AValue: TAiEffort);
begin
  FConversation.Effort := AValue;
end;

function TAiChat.GetInstructions: string;
begin
  Result := FConversation.Instructions;
end;

procedure TAiChat.SetInstructions(const AValue: string);
begin
  FConversation.Instructions := AValue;
end;

function TAiChat.GetMaxEarlierQuestions: Integer;
begin
  Result := FConversation.MaxEarlierQuestions;
end;

procedure TAiChat.SetMaxEarlierQuestions(AValue: Integer);
begin
  FConversation.MaxEarlierQuestions := Max(0, AValue);
end;

function TAiChat.GetMaxTokens: Integer;
begin
  Result := FConversation.MaxTokens;
end;

procedure TAiChat.SetMaxTokens(AValue: Integer);
begin
  FConversation.MaxTokens := Max(1, AValue);
end;

function TAiChat.GetModel: string;
begin
  Result := FConversation.Model;
end;

procedure TAiChat.SetModel(const AValue: string);
begin
  FConversation.Model := AValue;
end;

function TAiChat.GetPlaceholder: string;
begin
  Result := FInput.Placeholder;
end;

procedure TAiChat.SetPlaceholder(const AValue: string);
begin
  FInput.Placeholder := AValue;
end;

{$ENDREGION}

var
  AiChatResStrings: array[0..23] of TResStringItem;

initialization
  AiChatResStrings[0].Res := @SAiChatSend; AiChatResStrings[0].Name := 'SAiChatSend';
  AiChatResStrings[1].Res := @SAiChatStop; AiChatResStrings[1].Name := 'SAiChatStop';
  AiChatResStrings[2].Res := @SAiChatAttach; AiChatResStrings[2].Name := 'SAiChatAttach';
  AiChatResStrings[3].Res := @SAiChatRemoveFile; AiChatResStrings[3].Name := 'SAiChatRemoveFile';
  AiChatResStrings[4].Res := @SAiChatCopy; AiChatResStrings[4].Name := 'SAiChatCopy';
  AiChatResStrings[5].Res := @SAiChatCopyCode; AiChatResStrings[5].Name := 'SAiChatCopyCode';
  AiChatResStrings[6].Res := @SAiChatSelectAll; AiChatResStrings[6].Name := 'SAiChatSelectAll';
  AiChatResStrings[7].Res := @SAiChatAskAgain; AiChatResStrings[7].Name := 'SAiChatAskAgain';
  AiChatResStrings[8].Res := @SAiChatMessages; AiChatResStrings[8].Name := 'SAiChatMessages';
  AiChatResStrings[9].Res := @SAiChatUser; AiChatResStrings[9].Name := 'SAiChatUser';
  AiChatResStrings[10].Res := @SAiChatModel; AiChatResStrings[10].Name := 'SAiChatModel';
  AiChatResStrings[11].Res := @SAiChatFilter; AiChatResStrings[11].Name := 'SAiChatFilter';
  AiChatResStrings[12].Res := @SAiChatFileProblem; AiChatResStrings[12].Name := 'SAiChatFileProblem';
  AiChatResStrings[13].Res := @SAiChatTruncated; AiChatResStrings[13].Name := 'SAiChatTruncated';
  AiChatResStrings[14].Res := @SAiChatNoRoom; AiChatResStrings[14].Name := 'SAiChatNoRoom';
  AiChatResStrings[15].Res := @SAiChatRefused; AiChatResStrings[15].Name := 'SAiChatRefused';
  AiChatResStrings[16].Res := @SAiChatNoKey; AiChatResStrings[16].Name := 'SAiChatNoKey';
  AiChatResStrings[17].Res := @SAiChatNotInstalled; AiChatResStrings[17].Name := 'SAiChatNotInstalled';
  AiChatResStrings[18].Res := @SAiChatNoCredit; AiChatResStrings[18].Name := 'SAiChatNoCredit';
  AiChatResStrings[19].Res := @SAiChatBusy; AiChatResStrings[19].Name := 'SAiChatBusy';
  AiChatResStrings[20].Res := @SAiChatOffline; AiChatResStrings[20].Name := 'SAiChatOffline';
  AiChatResStrings[21].Res := @SAiChatTimedOut; AiChatResStrings[21].Name := 'SAiChatTimedOut';
  AiChatResStrings[22].Res := @SAiChatCancelled; AiChatResStrings[22].Name := 'SAiChatCancelled';
  AiChatResStrings[23].Res := @SAiChatInvalid; AiChatResStrings[23].Name := 'SAiChatInvalid';
  RegisterLangStrings('Vcl.AiChat', AiChatResStrings);

finalization
  UnregisterLangStrings(AiChatResStrings);

end.
