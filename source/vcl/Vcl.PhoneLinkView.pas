unit Vcl.PhoneLinkView;

{ What a TPhoneLink is doing, on a form: the QR code of its address for the phone's camera, the address under it, and
  whether a phone has come and what it has sent.

    PhoneLinkView1.Link := PhoneLink1;
    PhoneLink1.Start;

  It only shows: opening and closing is the link's (Start, Stop). The code is black on white whatever the theme, as a
  camera reads it by its contrast. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Timers,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Barcode,

  Net.PhoneLink;
{$ENDREGION}

type
  /// <summary>Shows the address of a <c>TPhoneLink</c> as a QR code, and tells of the connection and of what arrived.</summary>
  [ComponentPlatforms(pfidWindows)]
  TPhoneLinkView = class(TCustomControl, IAccessibleControl)
  private
    FLink: TPhoneLink;
    { the code of the address; drawn here, never on a form itself }
    FCode: TBarcode;
    { the time that is left }
    FClock: TTimer;
    FShowAddress: Boolean;
    FShowStatus: Boolean;
    FShownTime: string;
    procedure SetLink(AValue: TPhoneLink);
    procedure SetShowAddress(AValue: Boolean);
    procedure SetShowStatus(AValue: Boolean);
    procedure LinkChanged(ASender: TObject);
    procedure ClockTick(ASender: TObject);
    function GetAddressText: string;
    function GetStatusText: string;
    function GetTimeText: string;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure ApplyLanguage; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { the lines under the code, as they are shown }
    property AddressText: string read GetAddressText;
    property StatusText: string read GetStatusText;
    property TimeText: string read GetTimeText;
    { where the code is drawn, with the white around it; empty when there is none or no room for it }
    function CodeRect: TRect;

    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    property Link: TPhoneLink read FLink write SetLink;
    { the address in letters under the code, for a phone that cannot read the code }
    property ShowAddress: Boolean read FShowAddress write SetShowAddress default True;
    { whether a phone has come, what was received, the time that is left }
    property ShowStatus: Boolean read FShowStatus write SetShowStatus default True;

    property Align;
    property AlignWithMargins;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property Hint;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property StyleClass;
    property Visible;
    property Width;
    property Height;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Barcode.Types,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Themes;
{$ENDREGION}

resourcestring
  SPhoneLinkViewName = '휴대폰 연결';
  SPhoneLinkViewOff = '꺼져 있음';
  SPhoneLinkViewWaiting = '휴대폰을 기다리는 중';
  SPhoneLinkViewConnected = '휴대폰이 연결됨';
  SPhoneLinkViewExpired = '연결 시간이 끝남';
  SPhoneLinkViewPhotos = '사진 %d장';
  SPhoneLinkViewTexts = '글 %d건';
  SPhoneLinkViewBarcodes = '바코드 %d건';
  SPhoneLinkViewMinutes = '남은 시간 %d분';
  SPhoneLinkViewSeconds = '남은 시간 %d초';

var
  PhoneLinkViewResStrings: array[0..8] of TResStringItem;

const
  { in the designer, where no link listens: what the control is }
  SampleAddress = 'http://192.168.0.10:48210/';
  EdgeGap = 8;
  { white around the code, in the tile }
  TileMargin = 4;
  TileRadius = 8;
  LineGap = 4;
  Separator = ' · ';

constructor TPhoneLinkView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 240;
  Height := 300;
  FShowAddress := True;
  FShowStatus := True;

  FCode := TBarcode.Create(nil);
  FCode.Symbology := bcsQrcode;
  FCode.ShowText := False;
  FCode.QuietZones := True;
  FCode.Data := '';

  FClock := TTimer.Create(Self);
  FClock.Enabled := False;
  FClock.Interval := 1000;
  FClock.OnTimer := ClockTick;
end;

destructor TPhoneLinkView.Destroy;
begin
  SetLink(nil);
  FCode.Free;
  inherited Destroy;
end;

procedure TPhoneLinkView.SetLink(AValue: TPhoneLink);
begin
  if AValue = FLink then
    Exit;

  if FLink <> nil then
  begin
    FLink.RemoveObserver(LinkChanged);
    FLink.RemoveFreeNotification(Self);
  end;

  FLink := AValue;
  if FLink <> nil then
  begin
    FLink.FreeNotification(Self);
    FLink.AddObserver(LinkChanged);
  end;

  if not (csDestroying in ComponentState) then
    LinkChanged(FLink);
end;

procedure TPhoneLinkView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FLink) then
  begin
    { it is going: nothing of it is called any more }
    FLink := nil;
    if not (csDestroying in ComponentState) then
      LinkChanged(nil);
  end;
end;

procedure TPhoneLinkView.SetShowAddress(AValue: Boolean);
begin
  if AValue = FShowAddress then
    Exit;
  FShowAddress := AValue;
  Invalidate;
end;

procedure TPhoneLinkView.SetShowStatus(AValue: Boolean);
begin
  if AValue = FShowStatus then
    Exit;
  FShowStatus := AValue;
  Invalidate;
end;

procedure TPhoneLinkView.LinkChanged(ASender: TObject);
begin
  FClock.Enabled := (FLink <> nil) and FLink.Active and (FLink.SecondsLeft >= 0)
    and not (csDesigning in ComponentState);
  FShownTime := GetTimeText;
  Invalidate;
end;

procedure TPhoneLinkView.ClockTick(ASender: TObject);
begin
  var Time := GetTimeText;
  if Time <> FShownTime then
  begin
    FShownTime := Time;
    Invalidate;
  end;
end;

procedure TPhoneLinkView.ApplyLanguage;
begin
  inherited;
  FShownTime := GetTimeText;
  Invalidate;
end;

function TPhoneLinkView.GetAddressText: string;
begin
  if csDesigning in ComponentState then
    Result := SampleAddress
  else if FLink <> nil then
    Result := FLink.Url
  else
    Result := '';
end;

function TPhoneLinkView.GetStatusText: string;
begin
  if (FLink = nil) or (FLink.State = plsStopped) then
    Exit(SRes(@SPhoneLinkViewOff));
  if FLink.State = plsExpired then
    Exit(SRes(@SPhoneLinkViewExpired));

  if FLink.PhoneConnected then
    Result := SRes(@SPhoneLinkViewConnected)
  else
    Result := SRes(@SPhoneLinkViewWaiting);
  if FLink.PhotosReceived > 0 then
    Result := Result + Separator + SRes(@SPhoneLinkViewPhotos, [FLink.PhotosReceived]);
  if FLink.TextsReceived > 0 then
    Result := Result + Separator + SRes(@SPhoneLinkViewTexts, [FLink.TextsReceived]);
  if FLink.BarcodesReceived > 0 then
    Result := Result + Separator + SRes(@SPhoneLinkViewBarcodes, [FLink.BarcodesReceived]);
end;

function TPhoneLinkView.GetTimeText: string;
begin
  Result := '';
  if (FLink = nil) or not FLink.Active then
    Exit;

  var Seconds := FLink.SecondsLeft;
  if Seconds < 0 then
    Exit;
  if Seconds >= 60 then
    Result := SRes(@SPhoneLinkViewMinutes, [(Seconds + 59) div 60])
  else
    Result := SRes(@SPhoneLinkViewSeconds, [Seconds]);
end;

{ the square of the code and its lines: the lines take what they need at the bottom, the code the rest }
function TPhoneLinkView.CodeRect: TRect;
begin
  Result := TRect.Empty;
  if GetAddressText = '' then
    Exit;

  var Lines := 0;
  if FShowAddress then
    Inc(Lines);
  if FShowStatus then
  begin
    Inc(Lines);
    if GetTimeText <> '' then
      Inc(Lines);
  end;

  var LineHeight := Sc(Abs(Font.Size) * 2 + LineGap);
  var Side := Height - 2 * Sc(EdgeGap) - Lines * LineHeight;
  if Width - 2 * Sc(EdgeGap) < Side then
    Side := Width - 2 * Sc(EdgeGap);
  if Side < Sc(48) then
    Exit;

  Result.Left := (Width - Side) div 2;
  Result.Top := Sc(EdgeGap) + (Height - 2 * Sc(EdgeGap) - Lines * LineHeight - Side) div 2;
  Result.Right := Result.Left + Side;
  Result.Bottom := Result.Top + Side;
end;

procedure TPhoneLinkView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(BackgroundColor(Theme('bg')));

  var Address := GetAddressText;
  var Tile := CodeRect;
  var LineHeight := Sc(Abs(Font.Size) * 2 + LineGap);
  var LineTop := (Height - LineHeight) div 2;

  if not Tile.IsEmpty then
  begin
    D2D.FillRoundRect(Tile, Sc(TileRadius), clWhite);

    FCode.Data := Address;
    var Inner := Tile;
    Inner.Inflate(-Sc(TileMargin), -Sc(TileMargin));
    var SavedMode := D2D.AntialiasMode;
    { the edges of the modules stay sharp: a camera reads their widths }
    D2D.AntialiasMode := aaAliased;
    try
      FCode.RenderTo(D2D, RectF(Inner.Left, Inner.Top, Inner.Right, Inner.Bottom), True);
    finally
      D2D.AntialiasMode := SavedMode;
    end;
    LineTop := Tile.Bottom + Sc(LineGap);
  end
  else if FShowAddress and (Address <> '') then
    LineTop := LineTop - LineHeight;

  D2D.SetFont(Font.Name, Abs(Font.Size));
  var Line := Rect(Sc(EdgeGap), LineTop, Width - Sc(EdgeGap), LineTop + LineHeight);
  if FShowAddress and (Address <> '') then
  begin
    D2D.DrawTextRect(Line, Address, taCenter, Theme('text.secondary'), 1.0, 0);
    Line.Offset(0, LineHeight);
  end;

  if FShowStatus then
  begin
    D2D.DrawTextRect(Line, GetStatusText, taCenter, Theme('text'), 1.0, 0);
    Line.Offset(0, LineHeight);
    var Time := GetTimeText;
    if Time <> '' then
      D2D.DrawTextRect(Line, Time, taCenter, Theme('text.secondary'), 1.0, 0);
  end;
end;

{$REGION 'IAccessibleControl'}

function TPhoneLinkView.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TPhoneLinkView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
    Result := SRes(@SPhoneLinkViewName);
end;

{ what a screen reader says is the address and the state, not the squares }
function TPhoneLinkView.UIAValue: string;
begin
  Result := GetAddressText;
  if Result <> '' then
    Result := Result + ' ';
  Result := Result + GetStatusText;
  if GetTimeText <> '' then
    Result := Result + Separator + GetTimeText;
end;

function TPhoneLinkView.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TPhoneLinkView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPhoneLinkView.UIAInvoke;
begin
end;

function TPhoneLinkView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPhoneLinkView.UIAToggle;
begin
end;

function TPhoneLinkView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPhoneLinkView.UIASetValue(const AValue: string);
begin
end;

function TPhoneLinkView.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TPhoneLinkView.UIAElementInvoke(const AId: Integer);
begin
end;

procedure TPhoneLinkView.UIAElementSelect(const AId: Integer);
begin
end;

procedure TPhoneLinkView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
end;

function TPhoneLinkView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TPhoneLinkView.UIASelectSelf;
begin
end;

procedure TPhoneLinkView.UIAElementToggle(const AId: Integer);
begin
end;

function TPhoneLinkView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TPhoneLinkView.UIARangeSetValue(const AValue: Double);
begin
end;

function TPhoneLinkView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TPhoneLinkView.UIAExpandSelf(const AExpand: Boolean);
begin
end;

{$ENDREGION}

initialization
  PhoneLinkViewResStrings[0].Res := @SPhoneLinkViewName; PhoneLinkViewResStrings[0].Name := 'SPhoneLinkViewName';
  PhoneLinkViewResStrings[1].Res := @SPhoneLinkViewOff; PhoneLinkViewResStrings[1].Name := 'SPhoneLinkViewOff';
  PhoneLinkViewResStrings[2].Res := @SPhoneLinkViewWaiting; PhoneLinkViewResStrings[2].Name := 'SPhoneLinkViewWaiting';
  PhoneLinkViewResStrings[3].Res := @SPhoneLinkViewConnected; PhoneLinkViewResStrings[3].Name := 'SPhoneLinkViewConnected';
  PhoneLinkViewResStrings[4].Res := @SPhoneLinkViewExpired; PhoneLinkViewResStrings[4].Name := 'SPhoneLinkViewExpired';
  PhoneLinkViewResStrings[5].Res := @SPhoneLinkViewPhotos; PhoneLinkViewResStrings[5].Name := 'SPhoneLinkViewPhotos';
  PhoneLinkViewResStrings[6].Res := @SPhoneLinkViewTexts; PhoneLinkViewResStrings[6].Name := 'SPhoneLinkViewTexts';
  PhoneLinkViewResStrings[7].Res := @SPhoneLinkViewMinutes; PhoneLinkViewResStrings[7].Name := 'SPhoneLinkViewMinutes';
  PhoneLinkViewResStrings[8].Res := @SPhoneLinkViewSeconds; PhoneLinkViewResStrings[8].Name := 'SPhoneLinkViewSeconds';
  RegisterLangStrings('Vcl.PhoneLinkView', PhoneLinkViewResStrings);

finalization
  UnregisterLangStrings(PhoneLinkViewResStrings);

end.
