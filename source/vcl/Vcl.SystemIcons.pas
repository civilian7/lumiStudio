/// <summary>
///   The icons Windows itself draws with, by name: those of its icon fonts, Segoe Fluent Icons (Windows 11) and
///   Segoe MDL2 Assets (Windows 10).
/// </summary>
/// <remarks>
///   <para>Any <c>IconName</c> takes one with the prefix <c>segoe:</c> - <c>segoe:Save</c>, or by its code,
///   <c>segoe:E74E</c>. The icon registry (<c>Vcl.Svg</c>) asks here for a name it does not have, and gets the
///   glyph's outline as a path: it is coloured, scaled and dimmed as every other icon is.</para>
///   <para>In a text, <c>TSystemIcons.Text('Save')</c> is the character and <c>TSystemIcons.FontFamily</c> the font.</para>
///   <para>The names are Microsoft's. The fonts are Windows' and are not shipped with a program: an icon Windows
///   does not have on this computer is not drawn.</para>
/// </remarks>
unit Vcl.SystemIcons;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>The icons of Windows' icon fonts by name. For the main thread.</summary>
  TSystemIcons = class
  public const
    /// <summary>What an icon name of this kind starts with.</summary>
    Prefix = 'segoe:';
    /// <summary>The side of the square the paths are drawn in.</summary>
    ViewBox = 2048;
  strict private
    class var FCodes: TDictionary<string, Word>;
    { the names without a glyph: not looked for again at every paint }
    class var FMissing: TDictionary<string, Boolean>;
    class var FFontFamily: string;
    class destructor Destroy;
    class function OutlineIn(const AFamily: string; ACode: Word; out APathData: string): Boolean; static;
  public
    /// <summary>The character code of an icon, by its name (upper and lower case alike) or by four hexadecimal
    ///   digits. 0: no such icon.</summary>
    class function CodeOf(const AName: string): Word; static;
    /// <summary>The icon as text, to be shown in <see cref="FontFamily"/>. Empty: no such icon.</summary>
    class function Text(const AName: string): string; static;
    /// <summary>The icon font of this Windows.</summary>
    class function FontFamily: string; static;
    /// <summary>All names, sorted, without the prefix.</summary>
    class function Names: TArray<string>; static;
    /// <summary>The outline of an icon as SVG path data in a square of <see cref="ViewBox"/>.</summary>
    /// <param name="AIconName">The name with its prefix. One without it is not a system icon.</param>
    /// <param name="APathData">The path; empty when there is none.</param>
    class function PathOf(const AIconName: string; out APathData: string): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  TSystemIconEntry = record
    Caption: string;
    Code: Word;
  end;

const
  { Windows 11's, then Windows 10's }
  IconFonts: array[0..1] of string = ('Segoe Fluent Icons', 'Segoe MDL2 Assets');

  SystemIconList: array[0..1352] of TSystemIconEntry =
    ((Caption: 'GlobalNavigationButton'; Code: $E700), (Caption: 'Wifi'; Code: $E701), (Caption: 'Bluetooth'; Code: $E702),
    (Caption: 'Connect'; Code: $E703), (Caption: 'InternetSharing'; Code: $E704), (Caption: 'VPN'; Code: $E705),
    (Caption: 'Brightness'; Code: $E706), (Caption: 'MapPin'; Code: $E707), (Caption: 'QuietHours'; Code: $E708),
    (Caption: 'Airplane'; Code: $E709), (Caption: 'Tablet'; Code: $E70A), (Caption: 'QuickNote'; Code: $E70B),
    (Caption: 'RememberedDevice'; Code: $E70C), (Caption: 'ChevronDown'; Code: $E70D), (Caption: 'ChevronUp'; Code: $E70E),
    (Caption: 'Edit'; Code: $E70F), (Caption: 'Add'; Code: $E710), (Caption: 'Cancel'; Code: $E711),
    (Caption: 'More'; Code: $E712), (Caption: 'Settings'; Code: $E713), (Caption: 'Video'; Code: $E714),
    (Caption: 'Mail'; Code: $E715), (Caption: 'People'; Code: $E716), (Caption: 'Phone'; Code: $E717),
    (Caption: 'Pin'; Code: $E718), (Caption: 'Shop'; Code: $E719), (Caption: 'Stop'; Code: $E71A), (Caption: 'Link'; Code: $E71B),
    (Caption: 'Filter'; Code: $E71C), (Caption: 'AllApps'; Code: $E71D), (Caption: 'Zoom'; Code: $E71E),
    (Caption: 'ZoomOut'; Code: $E71F), (Caption: 'Microphone'; Code: $E720), (Caption: 'Search'; Code: $E721),
    (Caption: 'Camera'; Code: $E722), (Caption: 'Attach'; Code: $E723), (Caption: 'Send'; Code: $E724),
    (Caption: 'SendFill'; Code: $E725), (Caption: 'WalkSolid'; Code: $E726), (Caption: 'InPrivate'; Code: $E727),
    (Caption: 'FavoriteList'; Code: $E728), (Caption: 'PageSolid'; Code: $E729), (Caption: 'Forward'; Code: $E72A),
    (Caption: 'Back'; Code: $E72B), (Caption: 'Refresh'; Code: $E72C), (Caption: 'Share'; Code: $E72D),
    (Caption: 'Lock'; Code: $E72E), (Caption: 'ReportHacked'; Code: $E730), (Caption: 'EMI'; Code: $E731),
    (Caption: 'FavoriteStar'; Code: $E734), (Caption: 'FavoriteStarFill'; Code: $E735), (Caption: 'ReadingMode'; Code: $E736),
    (Caption: 'Favicon'; Code: $E737), (Caption: 'Remove'; Code: $E738), (Caption: 'Checkbox'; Code: $E739),
    (Caption: 'CheckboxComposite'; Code: $E73A), (Caption: 'CheckboxFill'; Code: $E73B),
    (Caption: 'CheckboxIndeterminate'; Code: $E73C), (Caption: 'CheckboxCompositeReversed'; Code: $E73D),
    (Caption: 'CheckMark'; Code: $E73E), (Caption: 'BackToWindow'; Code: $E73F), (Caption: 'FullScreen'; Code: $E740),
    (Caption: 'ResizeTouchLarger'; Code: $E741), (Caption: 'ResizeTouchSmaller'; Code: $E742),
    (Caption: 'ResizeMouseSmall'; Code: $E743), (Caption: 'ResizeMouseMedium'; Code: $E744),
    (Caption: 'ResizeMouseWide'; Code: $E745), (Caption: 'ResizeMouseTall'; Code: $E746),
    (Caption: 'ResizeMouseLarge'; Code: $E747), (Caption: 'SwitchUser'; Code: $E748), (Caption: 'Print'; Code: $E749),
    (Caption: 'Up'; Code: $E74A), (Caption: 'Down'; Code: $E74B), (Caption: 'OEM'; Code: $E74C), (Caption: 'Delete'; Code: $E74D),
    (Caption: 'Save'; Code: $E74E), (Caption: 'Mute'; Code: $E74F), (Caption: 'BackSpaceQWERTY'; Code: $E750),
    (Caption: 'ReturnKey'; Code: $E751), (Caption: 'UpArrowShiftKey'; Code: $E752), (Caption: 'Cloud'; Code: $E753),
    (Caption: 'Flashlight'; Code: $E754), (Caption: 'RotationLock'; Code: $E755), (Caption: 'CommandPrompt'; Code: $E756),
    (Caption: 'SIPMove'; Code: $E759), (Caption: 'SIPUndock'; Code: $E75A), (Caption: 'SIPRedock'; Code: $E75B),
    (Caption: 'EraseTool'; Code: $E75C), (Caption: 'UnderscoreSpace'; Code: $E75D), (Caption: 'GripperTool'; Code: $E75E),
    (Caption: 'Dialpad'; Code: $E75F), (Caption: 'PageLeft'; Code: $E760), (Caption: 'PageRight'; Code: $E761),
    (Caption: 'MultiSelect'; Code: $E762), (Caption: 'KeyboardLeftHanded'; Code: $E763),
    (Caption: 'KeyboardRightHanded'; Code: $E764), (Caption: 'KeyboardClassic'; Code: $E765),
    (Caption: 'KeyboardSplit'; Code: $E766), (Caption: 'Volume'; Code: $E767), (Caption: 'Play'; Code: $E768),
    (Caption: 'Pause'; Code: $E769), (Caption: 'ChevronLeft'; Code: $E76B), (Caption: 'ChevronRight'; Code: $E76C),
    (Caption: 'InkingTool'; Code: $E76D), (Caption: 'Emoji2'; Code: $E76E), (Caption: 'GripperBarHorizontal'; Code: $E76F),
    (Caption: 'System'; Code: $E770), (Caption: 'Personalize'; Code: $E771), (Caption: 'Devices'; Code: $E772),
    (Caption: 'SearchAndApps'; Code: $E773), (Caption: 'Globe'; Code: $E774), (Caption: 'TimeLanguage'; Code: $E775),
    (Caption: 'EaseOfAccess'; Code: $E776), (Caption: 'UpdateRestore'; Code: $E777), (Caption: 'HangUp'; Code: $E778),
    (Caption: 'ContactInfo'; Code: $E779), (Caption: 'Unpin'; Code: $E77A), (Caption: 'Contact'; Code: $E77B),
    (Caption: 'Memo'; Code: $E77C), (Caption: 'IncomingCall'; Code: $E77E), (Caption: 'Paste'; Code: $E77F),
    (Caption: 'PhoneBook'; Code: $E780), (Caption: 'LEDLight'; Code: $E781), (Caption: 'Error'; Code: $E783),
    (Caption: 'GripperBarVertical'; Code: $E784), (Caption: 'Unlock'; Code: $E785), (Caption: 'Slideshow'; Code: $E786),
    (Caption: 'Calendar'; Code: $E787), (Caption: 'GripperResize'; Code: $E788), (Caption: 'Megaphone'; Code: $E789),
    (Caption: 'Trim'; Code: $E78A), (Caption: 'NewWindow'; Code: $E78B), (Caption: 'SaveLocal'; Code: $E78C),
    (Caption: 'Color'; Code: $E790), (Caption: 'DataSense'; Code: $E791), (Caption: 'SaveAs'; Code: $E792),
    (Caption: 'Light'; Code: $E793), (Caption: 'AspectRatio'; Code: $E799), (Caption: 'DataSenseBar'; Code: $E7A5),
    (Caption: 'Redo'; Code: $E7A6), (Caption: 'Undo'; Code: $E7A7), (Caption: 'Crop'; Code: $E7A8),
    (Caption: 'OpenWith'; Code: $E7AC), (Caption: 'Rotate'; Code: $E7AD), (Caption: 'RedEye'; Code: $E7B3),
    (Caption: 'SetlockScreen'; Code: $E7B5), (Caption: 'MapPin2'; Code: $E7B7), (Caption: 'Package'; Code: $E7B8),
    (Caption: 'Warning'; Code: $E7BA), (Caption: 'ReadingList'; Code: $E7BC), (Caption: 'Education'; Code: $E7BE),
    (Caption: 'ShoppingCart'; Code: $E7BF), (Caption: 'Train'; Code: $E7C0), (Caption: 'Flag'; Code: $E7C1),
    (Caption: 'Page'; Code: $E7C3), (Caption: 'TaskView'; Code: $E7C4), (Caption: 'BrowsePhotos'; Code: $E7C5),
    (Caption: 'HalfStarLeft'; Code: $E7C6), (Caption: 'HalfStarRight'; Code: $E7C7), (Caption: 'Record'; Code: $E7C8),
    (Caption: 'TouchPointer'; Code: $E7C9), (Caption: 'LangJPN'; Code: $E7DE), (Caption: 'Ferry'; Code: $E7E3),
    (Caption: 'Highlight'; Code: $E7E6), (Caption: 'ActionCenterNotification'; Code: $E7E7),
    (Caption: 'PowerButton'; Code: $E7E8), (Caption: 'ResizeTouchNarrower'; Code: $E7EA),
    (Caption: 'ResizeTouchShorter'; Code: $E7EB), (Caption: 'DrivingMode'; Code: $E7EC),
    (Caption: 'RingerSilent'; Code: $E7ED), (Caption: 'OtherUser'; Code: $E7EE), (Caption: 'Admin'; Code: $E7EF),
    (Caption: 'CC'; Code: $E7F0), (Caption: 'SDCard'; Code: $E7F1), (Caption: 'CallForwarding'; Code: $E7F2),
    (Caption: 'SettingsDisplaySound'; Code: $E7F3), (Caption: 'TVMonitor'; Code: $E7F4), (Caption: 'Speakers'; Code: $E7F5),
    (Caption: 'Headphone'; Code: $E7F6), (Caption: 'DeviceLaptopPic'; Code: $E7F7),
    (Caption: 'DeviceLaptopNoPic'; Code: $E7F8), (Caption: 'DeviceMonitorRightPic'; Code: $E7F9),
    (Caption: 'DeviceMonitorLeftPic'; Code: $E7FA), (Caption: 'DeviceMonitorNoPic'; Code: $E7FB),
    (Caption: 'Game'; Code: $E7FC), (Caption: 'HorizontalTabKey'; Code: $E7FD),
    (Caption: 'StreetsideSplitMinimize'; Code: $E802), (Caption: 'StreetsideSplitExpand'; Code: $E803),
    (Caption: 'Car'; Code: $E804), (Caption: 'Walk'; Code: $E805), (Caption: 'Bus'; Code: $E806),
    (Caption: 'TiltUp'; Code: $E809), (Caption: 'TiltDown'; Code: $E80A), (Caption: 'CallControl'; Code: $E80B),
    (Caption: 'RotateMapRight'; Code: $E80C), (Caption: 'RotateMapLeft'; Code: $E80D), (Caption: 'Home'; Code: $E80F),
    (Caption: 'ParkingLocation'; Code: $E811), (Caption: 'MapCompassTop'; Code: $E812),
    (Caption: 'MapCompassBottom'; Code: $E813), (Caption: 'IncidentTriangle'; Code: $E814), (Caption: 'Touch'; Code: $E815),
    (Caption: 'MapDirections'; Code: $E816), (Caption: 'StartPoint'; Code: $E819), (Caption: 'StopPoint'; Code: $E81A),
    (Caption: 'EndPoint'; Code: $E81B), (Caption: 'History'; Code: $E81C), (Caption: 'Location'; Code: $E81D),
    (Caption: 'MapLayers'; Code: $E81E), (Caption: 'Accident'; Code: $E81F), (Caption: 'Work'; Code: $E821),
    (Caption: 'Construction'; Code: $E822), (Caption: 'Recent'; Code: $E823), (Caption: 'Bank'; Code: $E825),
    (Caption: 'DownloadMap'; Code: $E826), (Caption: 'InkingToolFill2'; Code: $E829), (Caption: 'HighlightFill2'; Code: $E82A),
    (Caption: 'EraseToolFill'; Code: $E82B), (Caption: 'EraseToolFill2'; Code: $E82C), (Caption: 'Dictionary'; Code: $E82D),
    (Caption: 'DictionaryAdd'; Code: $E82E), (Caption: 'ToolTip'; Code: $E82F), (Caption: 'ChromeBack'; Code: $E830),
    (Caption: 'ProvisioningPackage'; Code: $E835), (Caption: 'AddRemoteDevice'; Code: $E836),
    (Caption: 'FolderOpen'; Code: $E838), (Caption: 'Ethernet'; Code: $E839), (Caption: 'ShareBroadband'; Code: $E83A),
    (Caption: 'DirectAccess'; Code: $E83B), (Caption: 'DialUp'; Code: $E83C), (Caption: 'DefenderApp'; Code: $E83D),
    (Caption: 'BatteryCharging9'; Code: $E83E), (Caption: 'Battery10'; Code: $E83F), (Caption: 'Pinned'; Code: $E840),
    (Caption: 'PinFill'; Code: $E841), (Caption: 'PinnedFill'; Code: $E842), (Caption: 'PeriodKey'; Code: $E843),
    (Caption: 'PuncKey'; Code: $E844), (Caption: 'RevToggleKey'; Code: $E845), (Caption: 'RightArrowKeyTime1'; Code: $E846),
    (Caption: 'RightArrowKeyTime2'; Code: $E847), (Caption: 'LeftQuote'; Code: $E848), (Caption: 'RightQuote'; Code: $E849),
    (Caption: 'DownShiftKey'; Code: $E84A), (Caption: 'UpShiftKey'; Code: $E84B), (Caption: 'PuncKey0'; Code: $E84C),
    (Caption: 'PuncKeyLeftBottom'; Code: $E84D), (Caption: 'RightArrowKeyTime3'; Code: $E84E),
    (Caption: 'RightArrowKeyTime4'; Code: $E84F), (Caption: 'Battery0'; Code: $E850), (Caption: 'Battery1'; Code: $E851),
    (Caption: 'Battery2'; Code: $E852), (Caption: 'Battery3'; Code: $E853), (Caption: 'Battery4'; Code: $E854),
    (Caption: 'Battery5'; Code: $E855), (Caption: 'Battery6'; Code: $E856), (Caption: 'Battery7'; Code: $E857),
    (Caption: 'Battery8'; Code: $E858), (Caption: 'Battery9'; Code: $E859), (Caption: 'BatteryCharging0'; Code: $E85A),
    (Caption: 'BatteryCharging1'; Code: $E85B), (Caption: 'BatteryCharging2'; Code: $E85C),
    (Caption: 'BatteryCharging3'; Code: $E85D), (Caption: 'BatteryCharging4'; Code: $E85E),
    (Caption: 'BatteryCharging5'; Code: $E85F), (Caption: 'BatteryCharging6'; Code: $E860),
    (Caption: 'BatteryCharging7'; Code: $E861), (Caption: 'BatteryCharging8'; Code: $E862),
    (Caption: 'BatterySaver0'; Code: $E863), (Caption: 'BatterySaver1'; Code: $E864), (Caption: 'BatterySaver2'; Code: $E865),
    (Caption: 'BatterySaver3'; Code: $E866), (Caption: 'BatterySaver4'; Code: $E867), (Caption: 'BatterySaver5'; Code: $E868),
    (Caption: 'BatterySaver6'; Code: $E869), (Caption: 'BatterySaver7'; Code: $E86A), (Caption: 'BatterySaver8'; Code: $E86B),
    (Caption: 'SignalBars1'; Code: $E86C), (Caption: 'SignalBars2'; Code: $E86D), (Caption: 'SignalBars3'; Code: $E86E),
    (Caption: 'SignalBars4'; Code: $E86F), (Caption: 'SignalBars5'; Code: $E870), (Caption: 'SignalNotConnected'; Code: $E871),
    (Caption: 'Wifi1'; Code: $E872), (Caption: 'Wifi2'; Code: $E873), (Caption: 'Wifi3'; Code: $E874),
    (Caption: 'MobSIMLock'; Code: $E875), (Caption: 'MobSIMMissing'; Code: $E876), (Caption: 'Vibrate'; Code: $E877),
    (Caption: 'RoamingInternational'; Code: $E878), (Caption: 'RoamingDomestic'; Code: $E879),
    (Caption: 'CallForwardInternational'; Code: $E87A), (Caption: 'CallForwardRoaming'; Code: $E87B),
    (Caption: 'JpnRomanji'; Code: $E87C), (Caption: 'JpnRomanjiLock'; Code: $E87D), (Caption: 'JpnRomanjiShift'; Code: $E87E),
    (Caption: 'JpnRomanjiShiftLock'; Code: $E87F), (Caption: 'StatusDataTransfer'; Code: $E880),
    (Caption: 'StatusDataTransferVPN'; Code: $E881), (Caption: 'StatusDualSIM2'; Code: $E882),
    (Caption: 'StatusDualSIM2VPN'; Code: $E883), (Caption: 'StatusDualSIM1'; Code: $E884),
    (Caption: 'StatusDualSIM1VPN'; Code: $E885), (Caption: 'StatusSGLTE'; Code: $E886),
    (Caption: 'StatusSGLTECell'; Code: $E887), (Caption: 'StatusSGLTEDataVPN'; Code: $E888),
    (Caption: 'StatusVPN'; Code: $E889), (Caption: 'WifiHotspot'; Code: $E88A), (Caption: 'LanguageKor'; Code: $E88B),
    (Caption: 'LanguageCht'; Code: $E88C), (Caption: 'LanguageChs'; Code: $E88D), (Caption: 'USB'; Code: $E88E),
    (Caption: 'InkingToolFill'; Code: $E88F), (Caption: 'View'; Code: $E890), (Caption: 'HighlightFill'; Code: $E891),
    (Caption: 'Previous'; Code: $E892), (Caption: 'Next'; Code: $E893), (Caption: 'Clear'; Code: $E894),
    (Caption: 'Sync'; Code: $E895), (Caption: 'Download'; Code: $E896), (Caption: 'Help'; Code: $E897),
    (Caption: 'Upload'; Code: $E898), (Caption: 'Emoji'; Code: $E899), (Caption: 'TwoPage'; Code: $E89A),
    (Caption: 'LeaveChat'; Code: $E89B), (Caption: 'MailForward'; Code: $E89C), (Caption: 'RotateCamera'; Code: $E89E),
    (Caption: 'ClosePane'; Code: $E89F), (Caption: 'OpenPane'; Code: $E8A0), (Caption: 'PreviewLink'; Code: $E8A1),
    (Caption: 'AttachCamera'; Code: $E8A2), (Caption: 'ZoomIn'; Code: $E8A3), (Caption: 'Bookmarks'; Code: $E8A4),
    (Caption: 'Document'; Code: $E8A5), (Caption: 'ProtectedDocument'; Code: $E8A6), (Caption: 'OpenInNewWindow'; Code: $E8A7),
    (Caption: 'MailFill'; Code: $E8A8), (Caption: 'ViewAll'; Code: $E8A9), (Caption: 'VideoChat'; Code: $E8AA),
    (Caption: 'Switch'; Code: $E8AB), (Caption: 'Rename'; Code: $E8AC), (Caption: 'Go'; Code: $E8AD),
    (Caption: 'SurfaceHub'; Code: $E8AE), (Caption: 'Remote'; Code: $E8AF), (Caption: 'Click'; Code: $E8B0),
    (Caption: 'Shuffle'; Code: $E8B1), (Caption: 'Movies'; Code: $E8B2), (Caption: 'SelectAll'; Code: $E8B3),
    (Caption: 'Orientation'; Code: $E8B4), (Caption: 'Import'; Code: $E8B5), (Caption: 'ImportAll'; Code: $E8B6),
    (Caption: 'Folder'; Code: $E8B7), (Caption: 'Webcam'; Code: $E8B8), (Caption: 'Picture'; Code: $E8B9),
    (Caption: 'Caption'; Code: $E8BA), (Caption: 'ChromeClose'; Code: $E8BB), (Caption: 'ShowResults'; Code: $E8BC),
    (Caption: 'Message'; Code: $E8BD), (Caption: 'Leaf'; Code: $E8BE), (Caption: 'CalendarDay'; Code: $E8BF),
    (Caption: 'CalendarWeek'; Code: $E8C0), (Caption: 'Characters'; Code: $E8C1), (Caption: 'MailReplyAll'; Code: $E8C2),
    (Caption: 'Read'; Code: $E8C3), (Caption: 'ShowBcc'; Code: $E8C4), (Caption: 'HideBcc'; Code: $E8C5),
    (Caption: 'Cut'; Code: $E8C6), (Caption: 'PaymentCard'; Code: $E8C7), (Caption: 'Copy'; Code: $E8C8),
    (Caption: 'Important'; Code: $E8C9), (Caption: 'MailReply'; Code: $E8CA), (Caption: 'Sort'; Code: $E8CB),
    (Caption: 'MobileTablet'; Code: $E8CC), (Caption: 'DisconnectDrive'; Code: $E8CD), (Caption: 'MapDrive'; Code: $E8CE),
    (Caption: 'ContactPresence'; Code: $E8CF), (Caption: 'Priority'; Code: $E8D0), (Caption: 'GotoToday'; Code: $E8D1),
    (Caption: 'Font'; Code: $E8D2), (Caption: 'FontColor'; Code: $E8D3), (Caption: 'Contact2'; Code: $E8D4),
    (Caption: 'FolderFill'; Code: $E8D5), (Caption: 'Audio'; Code: $E8D6), (Caption: 'Permissions'; Code: $E8D7),
    (Caption: 'DisableUpdates'; Code: $E8D8), (Caption: 'Unfavorite'; Code: $E8D9), (Caption: 'OpenLocal'; Code: $E8DA),
    (Caption: 'Italic'; Code: $E8DB), (Caption: 'Underline'; Code: $E8DC), (Caption: 'Bold'; Code: $E8DD),
    (Caption: 'MoveToFolder'; Code: $E8DE), (Caption: 'LikeDislike'; Code: $E8DF), (Caption: 'Dislike'; Code: $E8E0),
    (Caption: 'Like'; Code: $E8E1), (Caption: 'AlignRight'; Code: $E8E2), (Caption: 'AlignCenter'; Code: $E8E3),
    (Caption: 'AlignLeft'; Code: $E8E4), (Caption: 'OpenFile'; Code: $E8E5), (Caption: 'ClearSelection'; Code: $E8E6),
    (Caption: 'FontDecrease'; Code: $E8E7), (Caption: 'FontIncrease'; Code: $E8E8), (Caption: 'FontSize'; Code: $E8E9),
    (Caption: 'CellPhone'; Code: $E8EA), (Caption: 'Reshare'; Code: $E8EB), (Caption: 'Tag'; Code: $E8EC),
    (Caption: 'RepeatOne'; Code: $E8ED), (Caption: 'RepeatAll'; Code: $E8EE), (Caption: 'Calculator'; Code: $E8EF),
    (Caption: 'Directions'; Code: $E8F0), (Caption: 'Library'; Code: $E8F1), (Caption: 'ChatBubbles'; Code: $E8F2),
    (Caption: 'PostUpdate'; Code: $E8F3), (Caption: 'NewFolder'; Code: $E8F4), (Caption: 'CalendarReply'; Code: $E8F5),
    (Caption: 'UnsyncFolder'; Code: $E8F6), (Caption: 'SyncFolder'; Code: $E8F7), (Caption: 'BlockContact'; Code: $E8F8),
    (Caption: 'SwitchApps'; Code: $E8F9), (Caption: 'AddFriend'; Code: $E8FA), (Caption: 'Accept'; Code: $E8FB),
    (Caption: 'GoToStart'; Code: $E8FC), (Caption: 'BulletedList'; Code: $E8FD), (Caption: 'Scan'; Code: $E8FE),
    (Caption: 'Preview'; Code: $E8FF), (Caption: 'Group'; Code: $E902), (Caption: 'ZeroBars'; Code: $E904),
    (Caption: 'OneBar'; Code: $E905), (Caption: 'TwoBars'; Code: $E906), (Caption: 'ThreeBars'; Code: $E907),
    (Caption: 'FourBars'; Code: $E908), (Caption: 'World'; Code: $E909), (Caption: 'Comment'; Code: $E90A),
    (Caption: 'MusicInfo'; Code: $E90B), (Caption: 'DockLeft'; Code: $E90C), (Caption: 'DockRight'; Code: $E90D),
    (Caption: 'DockBottom'; Code: $E90E), (Caption: 'Repair'; Code: $E90F), (Caption: 'Accounts'; Code: $E910),
    (Caption: 'DullSound'; Code: $E911), (Caption: 'Manage'; Code: $E912), (Caption: 'Street'; Code: $E913),
    (Caption: 'Printer3D'; Code: $E914), (Caption: 'RadioBullet'; Code: $E915), (Caption: 'Stopwatch'; Code: $E916),
    (Caption: 'Photo'; Code: $E91B), (Caption: 'ActionCenter'; Code: $E91C), (Caption: 'FullCircleMask'; Code: $E91F),
    (Caption: 'ChromeMinimize'; Code: $E921), (Caption: 'ChromeMaximize'; Code: $E922),
    (Caption: 'ChromeRestore'; Code: $E923), (Caption: 'Annotation'; Code: $E924), (Caption: 'BackSpaceQWERTYSm'; Code: $E925),
    (Caption: 'BackSpaceQWERTYMd'; Code: $E926), (Caption: 'Swipe'; Code: $E927), (Caption: 'Fingerprint'; Code: $E928),
    (Caption: 'Handwriting'; Code: $E929), (Caption: 'ChromeBackToWindow'; Code: $E92C),
    (Caption: 'ChromeFullScreen'; Code: $E92D), (Caption: 'KeyboardStandard'; Code: $E92E),
    (Caption: 'KeyboardDismiss'; Code: $E92F), (Caption: 'Completed'; Code: $E930), (Caption: 'ChromeAnnotate'; Code: $E931),
    (Caption: 'Label'; Code: $E932), (Caption: 'IBeam'; Code: $E933), (Caption: 'IBeamOutline'; Code: $E934),
    (Caption: 'FlickDown'; Code: $E935), (Caption: 'FlickUp'; Code: $E936), (Caption: 'FlickLeft'; Code: $E937),
    (Caption: 'FlickRight'; Code: $E938), (Caption: 'FeedbackApp'; Code: $E939), (Caption: 'MusicAlbum'; Code: $E93C),
    (Caption: 'Streaming'; Code: $E93E), (Caption: 'Code'; Code: $E943), (Caption: 'ReturnToWindow'; Code: $E944),
    (Caption: 'LightningBolt'; Code: $E945), (Caption: 'Info'; Code: $E946), (Caption: 'CalculatorMultiply'; Code: $E947),
    (Caption: 'CalculatorAddition'; Code: $E948), (Caption: 'CalculatorSubtract'; Code: $E949),
    (Caption: 'CalculatorDivide'; Code: $E94A), (Caption: 'CalculatorSquareroot'; Code: $E94B),
    (Caption: 'CalculatorPercentage'; Code: $E94C), (Caption: 'CalculatorNegate'; Code: $E94D),
    (Caption: 'CalculatorEqualTo'; Code: $E94E), (Caption: 'CalculatorBackspace'; Code: $E94F),
    (Caption: 'Component'; Code: $E950), (Caption: 'DMC'; Code: $E951), (Caption: 'Dock'; Code: $E952),
    (Caption: 'MultimediaDMS'; Code: $E953), (Caption: 'MultimediaDVR'; Code: $E954), (Caption: 'MultimediaPMP'; Code: $E955),
    (Caption: 'PrintfaxPrinterFile'; Code: $E956), (Caption: 'Sensor'; Code: $E957), (Caption: 'StorageOptical'; Code: $E958),
    (Caption: 'Communications'; Code: $E95A), (Caption: 'Headset'; Code: $E95B), (Caption: 'Projector'; Code: $E95D),
    (Caption: 'Health'; Code: $E95E), (Caption: 'Wire'; Code: $E95F), (Caption: 'Webcam2'; Code: $E960),
    (Caption: 'Input'; Code: $E961), (Caption: 'Mouse'; Code: $E962), (Caption: 'Smartcard'; Code: $E963),
    (Caption: 'SmartcardVirtual'; Code: $E964), (Caption: 'MediaStorageTower'; Code: $E965),
    (Caption: 'ReturnKeySm'; Code: $E966), (Caption: 'GameConsole'; Code: $E967), (Caption: 'Network'; Code: $E968),
    (Caption: 'StorageNetworkWireless'; Code: $E969), (Caption: 'StorageTape'; Code: $E96A),
    (Caption: 'ChevronUpSmall'; Code: $E96D), (Caption: 'ChevronDownSmall'; Code: $E96E),
    (Caption: 'ChevronLeftSmall'; Code: $E96F), (Caption: 'ChevronRightSmall'; Code: $E970),
    (Caption: 'ChevronUpMed'; Code: $E971), (Caption: 'ChevronDownMed'; Code: $E972), (Caption: 'ChevronLeftMed'; Code: $E973),
    (Caption: 'ChevronRightMed'; Code: $E974), (Caption: 'Devices2'; Code: $E975), (Caption: 'ExpandTile'; Code: $E976),
    (Caption: 'PC1'; Code: $E977), (Caption: 'PresenceChicklet'; Code: $E978), (Caption: 'PresenceChickletVideo'; Code: $E979),
    (Caption: 'Reply'; Code: $E97A), (Caption: 'SetTile'; Code: $E97B), (Caption: 'Type'; Code: $E97C),
    (Caption: 'Korean'; Code: $E97D), (Caption: 'HalfAlpha'; Code: $E97E), (Caption: 'FullAlpha'; Code: $E97F),
    (Caption: 'Key12On'; Code: $E980), (Caption: 'ChineseChangjie'; Code: $E981), (Caption: 'QWERTYOn'; Code: $E982),
    (Caption: 'QWERTYOff'; Code: $E983), (Caption: 'ChineseQuick'; Code: $E984), (Caption: 'Japanese'; Code: $E985),
    (Caption: 'FullHiragana'; Code: $E986), (Caption: 'FullKatakana'; Code: $E987), (Caption: 'HalfKatakana'; Code: $E988),
    (Caption: 'ChineseBoPoMoFo'; Code: $E989), (Caption: 'ChinesePinyin'; Code: $E98A),
    (Caption: 'ConstructionCone'; Code: $E98F), (Caption: 'XboxOneConsole'; Code: $E990), (Caption: 'Volume0'; Code: $E992),
    (Caption: 'Volume1'; Code: $E993), (Caption: 'Volume2'; Code: $E994), (Caption: 'Volume3'; Code: $E995),
    (Caption: 'BatteryUnknown'; Code: $E996), (Caption: 'WifiAttentionOverlay'; Code: $E998), (Caption: 'Robot'; Code: $E99A),
    (Caption: 'TapAndSend'; Code: $E9A1), (Caption: 'FitPage'; Code: $E9A6), (Caption: 'PasswordKeyShow'; Code: $E9A8),
    (Caption: 'PasswordKeyHide'; Code: $E9A9), (Caption: 'BidiLtr'; Code: $E9AA), (Caption: 'BidiRtl'; Code: $E9AB),
    (Caption: 'ForwardSm'; Code: $E9AC), (Caption: 'CommaKey'; Code: $E9AD), (Caption: 'DashKey'; Code: $E9AE),
    (Caption: 'DullSoundKey'; Code: $E9AF), (Caption: 'HalfDullSound'; Code: $E9B0),
    (Caption: 'RightDoubleQuote'; Code: $E9B1), (Caption: 'LeftDoubleQuote'; Code: $E9B2),
    (Caption: 'PuncKeyRightBottom'; Code: $E9B3), (Caption: 'PuncKey1'; Code: $E9B4), (Caption: 'PuncKey2'; Code: $E9B5),
    (Caption: 'PuncKey3'; Code: $E9B6), (Caption: 'PuncKey4'; Code: $E9B7), (Caption: 'PuncKey5'; Code: $E9B8),
    (Caption: 'PuncKey6'; Code: $E9B9), (Caption: 'PuncKey9'; Code: $E9BA), (Caption: 'PuncKey7'; Code: $E9BB),
    (Caption: 'PuncKey8'; Code: $E9BC), (Caption: 'Frigid'; Code: $E9CA), (Caption: 'Unknown'; Code: $E9CE),
    (Caption: 'AreaChart'; Code: $E9D2), (Caption: 'CheckList'; Code: $E9D5), (Caption: 'Diagnostic'; Code: $E9D9),
    (Caption: 'Equalizer'; Code: $E9E9), (Caption: 'Process'; Code: $E9F3), (Caption: 'Processing'; Code: $E9F5),
    (Caption: 'ReportDocument'; Code: $E9F9), (Caption: 'VideoSolid'; Code: $EA0C), (Caption: 'MixedMediaBadge'; Code: $EA0D),
    (Caption: 'DisconnectDisplay'; Code: $EA14), (Caption: 'Shield'; Code: $EA18), (Caption: 'Info2'; Code: $EA1F),
    (Caption: 'ActionCenterAsterisk'; Code: $EA21), (Caption: 'Beta'; Code: $EA24), (Caption: 'SaveCopy'; Code: $EA35),
    (Caption: 'List'; Code: $EA37), (Caption: 'Asterisk'; Code: $EA38), (Caption: 'ErrorBadge'; Code: $EA39),
    (Caption: 'CircleRing'; Code: $EA3A), (Caption: 'CircleFill'; Code: $EA3B), (Caption: 'MergeCall'; Code: $EA3C),
    (Caption: 'PrivateCall'; Code: $EA3D), (Caption: 'Record2'; Code: $EA3F), (Caption: 'AllAppsMirrored'; Code: $EA40),
    (Caption: 'BookmarksMirrored'; Code: $EA41), (Caption: 'BulletedListMirrored'; Code: $EA42),
    (Caption: 'CallForwardInternationalMirrored'; Code: $EA43), (Caption: 'CallForwardRoamingMirrored'; Code: $EA44),
    (Caption: 'ChromeBackMirrored'; Code: $EA47), (Caption: 'ClearSelectionMirrored'; Code: $EA48),
    (Caption: 'ClosePaneMirrored'; Code: $EA49), (Caption: 'ContactInfoMirrored'; Code: $EA4A),
    (Caption: 'DockRightMirrored'; Code: $EA4B), (Caption: 'DockLeftMirrored'; Code: $EA4C),
    (Caption: 'ExpandTileMirrored'; Code: $EA4E), (Caption: 'GoMirrored'; Code: $EA4F),
    (Caption: 'GripperResizeMirrored'; Code: $EA50), (Caption: 'HelpMirrored'; Code: $EA51),
    (Caption: 'ImportMirrored'; Code: $EA52), (Caption: 'ImportAllMirrored'; Code: $EA53),
    (Caption: 'LeaveChatMirrored'; Code: $EA54), (Caption: 'ListMirrored'; Code: $EA55),
    (Caption: 'MailForwardMirrored'; Code: $EA56), (Caption: 'MailReplyMirrored'; Code: $EA57),
    (Caption: 'MailReplyAllMirrored'; Code: $EA58), (Caption: 'OpenPaneMirrored'; Code: $EA5B),
    (Caption: 'OpenWithMirrored'; Code: $EA5C), (Caption: 'ParkingLocationMirrored'; Code: $EA5E),
    (Caption: 'ResizeMouseMediumMirrored'; Code: $EA5F), (Caption: 'ResizeMouseSmallMirrored'; Code: $EA60),
    (Caption: 'ResizeMouseTallMirrored'; Code: $EA61), (Caption: 'ResizeTouchNarrowerMirrored'; Code: $EA62),
    (Caption: 'SendMirrored'; Code: $EA63), (Caption: 'SendFillMirrored'; Code: $EA64),
    (Caption: 'ShowResultsMirrored'; Code: $EA65), (Caption: 'Media'; Code: $EA69), (Caption: 'SyncError'; Code: $EA6A),
    (Caption: 'Devices3'; Code: $EA6C), (Caption: 'SlowMotionOn'; Code: $EA79), (Caption: 'Lightbulb'; Code: $EA80),
    (Caption: 'StatusCircle'; Code: $EA81), (Caption: 'StatusTriangle'; Code: $EA82), (Caption: 'StatusError'; Code: $EA83),
    (Caption: 'StatusWarning'; Code: $EA84), (Caption: 'Puzzle'; Code: $EA86), (Caption: 'CalendarSolid'; Code: $EA89),
    (Caption: 'HomeSolid'; Code: $EA8A), (Caption: 'ParkingLocationSolid'; Code: $EA8B),
    (Caption: 'ContactSolid'; Code: $EA8C), (Caption: 'ConstructionSolid'; Code: $EA8D),
    (Caption: 'AccidentSolid'; Code: $EA8E), (Caption: 'Ringer'; Code: $EA8F), (Caption: 'PDF'; Code: $EA90),
    (Caption: 'ThoughtBubble'; Code: $EA91), (Caption: 'HeartBroken'; Code: $EA92),
    (Caption: 'BatteryCharging10'; Code: $EA93), (Caption: 'BatterySaver9'; Code: $EA94),
    (Caption: 'BatterySaver10'; Code: $EA95), (Caption: 'CallForwardingMirrored'; Code: $EA97),
    (Caption: 'MultiSelectMirrored'; Code: $EA98), (Caption: 'Broom'; Code: $EA99), (Caption: 'ForwardCall'; Code: $EAC2),
    (Caption: 'Trackers'; Code: $EADF), (Caption: 'Market'; Code: $EAFC), (Caption: 'PieSingle'; Code: $EB05),
    (Caption: 'StockDown'; Code: $EB0F), (Caption: 'StockUp'; Code: $EB11), (Caption: 'Design'; Code: $EB3C),
    (Caption: 'Website'; Code: $EB41), (Caption: 'Drop'; Code: $EB42), (Caption: 'Radar'; Code: $EB44),
    (Caption: 'BusSolid'; Code: $EB47), (Caption: 'FerrySolid'; Code: $EB48), (Caption: 'StartPointSolid'; Code: $EB49),
    (Caption: 'StopPointSolid'; Code: $EB4A), (Caption: 'EndPointSolid'; Code: $EB4B), (Caption: 'AirplaneSolid'; Code: $EB4C),
    (Caption: 'TrainSolid'; Code: $EB4D), (Caption: 'WorkSolid'; Code: $EB4E), (Caption: 'ReminderFill'; Code: $EB4F),
    (Caption: 'Reminder'; Code: $EB50), (Caption: 'Heart'; Code: $EB51), (Caption: 'HeartFill'; Code: $EB52),
    (Caption: 'EthernetError'; Code: $EB55), (Caption: 'EthernetWarning'; Code: $EB56),
    (Caption: 'StatusConnecting1'; Code: $EB57), (Caption: 'StatusConnecting2'; Code: $EB58),
    (Caption: 'StatusUnsecure'; Code: $EB59), (Caption: 'WifiError0'; Code: $EB5A), (Caption: 'WifiError1'; Code: $EB5B),
    (Caption: 'WifiError2'; Code: $EB5C), (Caption: 'WifiError3'; Code: $EB5D), (Caption: 'WifiError4'; Code: $EB5E),
    (Caption: 'WifiWarning0'; Code: $EB5F), (Caption: 'WifiWarning1'; Code: $EB60), (Caption: 'WifiWarning2'; Code: $EB61),
    (Caption: 'WifiWarning3'; Code: $EB62), (Caption: 'WifiWarning4'; Code: $EB63), (Caption: 'Devices4'; Code: $EB66),
    (Caption: 'NUIIris'; Code: $EB67), (Caption: 'NUIFace'; Code: $EB68), (Caption: 'EditMirrored'; Code: $EB7E),
    (Caption: 'NUIFPStartSlideHand'; Code: $EB82), (Caption: 'NUIFPStartSlideAction'; Code: $EB83),
    (Caption: 'NUIFPContinueSlideHand'; Code: $EB84), (Caption: 'NUIFPContinueSlideAction'; Code: $EB85),
    (Caption: 'NUIFPRollRightHand'; Code: $EB86), (Caption: 'NUIFPRollRightHandAction'; Code: $EB87),
    (Caption: 'NUIFPRollLeftHand'; Code: $EB88), (Caption: 'NUIFPRollLeftAction'; Code: $EB89),
    (Caption: 'NUIFPPressHand'; Code: $EB8A), (Caption: 'NUIFPPressAction'; Code: $EB8B),
    (Caption: 'NUIFPPressRepeatHand'; Code: $EB8C), (Caption: 'NUIFPPressRepeatAction'; Code: $EB8D),
    (Caption: 'StatusErrorFull'; Code: $EB90), (Caption: 'TaskViewExpanded'; Code: $EB91),
    (Caption: 'Certificate'; Code: $EB95), (Caption: 'BackSpaceQWERTYLg'; Code: $EB96), (Caption: 'ReturnKeyLg'; Code: $EB97),
    (Caption: 'FastForward'; Code: $EB9D), (Caption: 'Rewind'; Code: $EB9E), (Caption: 'Photo2'; Code: $EB9F),
    (Caption: 'MobBattery0'; Code: $EBA0), (Caption: 'MobBattery1'; Code: $EBA1), (Caption: 'MobBattery2'; Code: $EBA2),
    (Caption: 'MobBattery3'; Code: $EBA3), (Caption: 'MobBattery4'; Code: $EBA4), (Caption: 'MobBattery5'; Code: $EBA5),
    (Caption: 'MobBattery6'; Code: $EBA6), (Caption: 'MobBattery7'; Code: $EBA7), (Caption: 'MobBattery8'; Code: $EBA8),
    (Caption: 'MobBattery9'; Code: $EBA9), (Caption: 'obBattery10'; Code: $EBAA),
    (Caption: 'MobBatteryCharging0'; Code: $EBAB), (Caption: 'MobBatteryCharging1'; Code: $EBAC),
    (Caption: 'MobBatteryCharging2'; Code: $EBAD), (Caption: 'MobBatteryCharging3'; Code: $EBAE),
    (Caption: 'MobBatteryCharging4'; Code: $EBAF), (Caption: 'MobBatteryCharging5'; Code: $EBB0),
    (Caption: 'MobBatteryCharging6'; Code: $EBB1), (Caption: 'MobBatteryCharging7'; Code: $EBB2),
    (Caption: 'MobBatteryCharging8'; Code: $EBB3), (Caption: 'MobBatteryCharging9'; Code: $EBB4),
    (Caption: 'MobBatteryCharging10'; Code: $EBB5), (Caption: 'MobBatterySaver0'; Code: $EBB6),
    (Caption: 'MobBatterySaver1'; Code: $EBB7), (Caption: 'MobBatterySaver2'; Code: $EBB8),
    (Caption: 'MobBatterySaver3'; Code: $EBB9), (Caption: 'MobBatterySaver4'; Code: $EBBA),
    (Caption: 'MobBatterySaver5'; Code: $EBBB), (Caption: 'MobBatterySaver6'; Code: $EBBC),
    (Caption: 'MobBatterySaver7'; Code: $EBBD), (Caption: 'MobBatterySaver8'; Code: $EBBE),
    (Caption: 'MobBatterySaver9'; Code: $EBBF), (Caption: 'MobBatterySaver10'; Code: $EBC0),
    (Caption: 'DictionaryCloud'; Code: $EBC3), (Caption: 'ResetDrive'; Code: $EBC4), (Caption: 'VolumeBars'; Code: $EBC5),
    (Caption: 'Project'; Code: $EBC6), (Caption: 'AdjustHologram'; Code: $EBD2), (Caption: 'WifiCallBars'; Code: $EBD4),
    (Caption: 'WifiCall0'; Code: $EBD5), (Caption: 'WifiCall1'; Code: $EBD6), (Caption: 'WifiCall2'; Code: $EBD7),
    (Caption: 'WifiCall3'; Code: $EBD8), (Caption: 'WifiCall4'; Code: $EBD9), (Caption: 'Family'; Code: $EBDA),
    (Caption: 'LockFeedback'; Code: $EBDB), (Caption: 'DeviceDiscovery'; Code: $EBDE), (Caption: 'WindDirection'; Code: $EBE6),
    (Caption: 'RightArrowKeyTime0'; Code: $EBE7), (Caption: 'Bug'; Code: $EBE8), (Caption: 'TabletMode'; Code: $EBFC),
    (Caption: 'StatusCircleLeft'; Code: $EBFD), (Caption: 'StatusTriangleLeft'; Code: $EBFE),
    (Caption: 'StatusErrorLeft'; Code: $EBFF), (Caption: 'StatusWarningLeft'; Code: $EC00),
    (Caption: 'MobBatteryUnknown'; Code: $EC02), (Caption: 'NetworkTower'; Code: $EC05), (Caption: 'CityNext'; Code: $EC06),
    (Caption: 'CityNext2'; Code: $EC07), (Caption: 'Courthouse'; Code: $EC08), (Caption: 'Groceries'; Code: $EC09),
    (Caption: 'Sustainable'; Code: $EC0A), (Caption: 'BuildingEnergy'; Code: $EC0B), (Caption: 'ToggleFilled'; Code: $EC11),
    (Caption: 'ToggleBorder'; Code: $EC12), (Caption: 'SliderThumb'; Code: $EC13), (Caption: 'ToggleThumb'; Code: $EC14),
    (Caption: 'MiracastLogoSmall'; Code: $EC15), (Caption: 'MiracastLogoLarge'; Code: $EC16), (Caption: 'PLAP'; Code: $EC19),
    (Caption: 'Badge'; Code: $EC1B), (Caption: 'SignalRoaming'; Code: $EC1E), (Caption: 'MobileLocked'; Code: $EC20),
    (Caption: 'InsiderHubApp'; Code: $EC24), (Caption: 'PersonalFolder'; Code: $EC25), (Caption: 'HomeGroup'; Code: $EC26),
    (Caption: 'MyNetwork'; Code: $EC27), (Caption: 'KeyboardFull'; Code: $EC31), (Caption: 'Cafe'; Code: $EC32),
    (Caption: 'MobSignal1'; Code: $EC37), (Caption: 'MobSignal2'; Code: $EC38), (Caption: 'MobSignal3'; Code: $EC39),
    (Caption: 'MobSignal4'; Code: $EC3A), (Caption: 'MobSignal5'; Code: $EC3B), (Caption: 'MobWifi1'; Code: $EC3C),
    (Caption: 'MobWifi2'; Code: $EC3D), (Caption: 'MobWifi3'; Code: $EC3E), (Caption: 'MobWifi4'; Code: $EC3F),
    (Caption: 'MobAirplane'; Code: $EC40), (Caption: 'MobBluetooth'; Code: $EC41), (Caption: 'MobActionCenter'; Code: $EC42),
    (Caption: 'MobLocation'; Code: $EC43), (Caption: 'MobWifiHotspot'; Code: $EC44), (Caption: 'LanguageJpn'; Code: $EC45),
    (Caption: 'MobQuietHours'; Code: $EC46), (Caption: 'MobDrivingMode'; Code: $EC47), (Caption: 'SpeedOff'; Code: $EC48),
    (Caption: 'SpeedMedium'; Code: $EC49), (Caption: 'SpeedHigh'; Code: $EC4A), (Caption: 'ThisPC'; Code: $EC4E),
    (Caption: 'MusicNote'; Code: $EC4F), (Caption: 'FileExplorer'; Code: $EC50), (Caption: 'FileExplorerApp'; Code: $EC51),
    (Caption: 'LeftArrowKeyTime0'; Code: $EC52), (Caption: 'MicOff'; Code: $EC54), (Caption: 'MicSleep'; Code: $EC55),
    (Caption: 'MicError'; Code: $EC56), (Caption: 'PlaybackRate1x'; Code: $EC57), (Caption: 'PlaybackRateOther'; Code: $EC58),
    (Caption: 'CashDrawer'; Code: $EC59), (Caption: 'BarcodeScanner'; Code: $EC5A), (Caption: 'ReceiptPrinter'; Code: $EC5B),
    (Caption: 'MagStripeReader'; Code: $EC5C), (Caption: 'CompletedSolid'; Code: $EC61),
    (Caption: 'CompanionApp'; Code: $EC64), (Caption: 'Favicon2'; Code: $EC6C), (Caption: 'SwipeRevealArt'; Code: $EC6D),
    (Caption: 'MicOn'; Code: $EC71), (Caption: 'MicClipping'; Code: $EC72), (Caption: 'TabletSelected'; Code: $EC74),
    (Caption: 'MobileSelected'; Code: $EC75), (Caption: 'LaptopSelected'; Code: $EC76),
    (Caption: 'TVMonitorSelected'; Code: $EC77), (Caption: 'DeveloperTools'; Code: $EC7A),
    (Caption: 'MobCallForwarding'; Code: $EC7E), (Caption: 'MobCallForwardingMirrored'; Code: $EC7F),
    (Caption: 'BodyCam'; Code: $EC80), (Caption: 'PoliceCar'; Code: $EC81), (Caption: 'Draw'; Code: $EC87),
    (Caption: 'DrawSolid'; Code: $EC88), (Caption: 'LowerBrightness'; Code: $EC8A), (Caption: 'ScrollUpDown'; Code: $EC8F),
    (Caption: 'DateTime'; Code: $EC92), (Caption: 'Tiles'; Code: $ECA5), (Caption: 'PartyLeader'; Code: $ECA7),
    (Caption: 'AppIconDefault'; Code: $ECAA), (Caption: 'Calories'; Code: $ECAD), (Caption: 'BandBattery0'; Code: $ECB9),
    (Caption: 'BandBattery1'; Code: $ECBA), (Caption: 'BandBattery2'; Code: $ECBB), (Caption: 'BandBattery3'; Code: $ECBC),
    (Caption: 'BandBattery4'; Code: $ECBD), (Caption: 'BandBattery5'; Code: $ECBE), (Caption: 'BandBattery6'; Code: $ECBF),
    (Caption: 'AddSurfaceHub'; Code: $ECC4), (Caption: 'DevUpdate'; Code: $ECC5), (Caption: 'Unit'; Code: $ECC6),
    (Caption: 'AddTo'; Code: $ECC8), (Caption: 'RemoveFrom'; Code: $ECC9), (Caption: 'RadioBtnOff'; Code: $ECCA),
    (Caption: 'RadioBtnOn'; Code: $ECCB), (Caption: 'RadioBullet2'; Code: $ECCC), (Caption: 'ExploreContent'; Code: $ECCD),
    (Caption: 'Blocked2'; Code: $ECE4), (Caption: 'ScrollMode'; Code: $ECE7), (Caption: 'ZoomMode'; Code: $ECE8),
    (Caption: 'PanMode'; Code: $ECE9), (Caption: 'WiredUSB'; Code: $ECF0), (Caption: 'WirelessUSB'; Code: $ECF1),
    (Caption: 'USBSafeConnect'; Code: $ECF3), (Caption: 'ActionCenterNotificationMirrored'; Code: $ED0C),
    (Caption: 'ActionCenterMirrored'; Code: $ED0D), (Caption: 'SubscriptionAdd'; Code: $ED0E),
    (Caption: 'ResetDevice'; Code: $ED10), (Caption: 'SubscriptionAddMirrored'; Code: $ED11), (Caption: 'QRCode'; Code: $ED14),
    (Caption: 'Feedback'; Code: $ED15), (Caption: 'Subtitles'; Code: $ED1E), (Caption: 'SubtitlesAudio'; Code: $ED1F),
    (Caption: 'OpenFolderHorizontal'; Code: $ED25), (Caption: 'CalendarMirrored'; Code: $ED28),
    (Caption: 'MobeSIM'; Code: $ED2A), (Caption: 'MobeSIMNoProfile'; Code: $ED2B), (Caption: 'MobeSIMLocked'; Code: $ED2C),
    (Caption: 'MobeSIMBusy'; Code: $ED2D), (Caption: 'SignalError'; Code: $ED2E),
    (Caption: 'StreamingEnterprise'; Code: $ED2F), (Caption: 'Headphone0'; Code: $ED30), (Caption: 'Headphone1'; Code: $ED31),
    (Caption: 'Headphone2'; Code: $ED32), (Caption: 'Headphone3'; Code: $ED33), (Caption: 'Apps'; Code: $ED35),
    (Caption: 'KeyboardBrightness'; Code: $ED39), (Caption: 'KeyboardLowerBrightness'; Code: $ED3A),
    (Caption: 'SkipBack10'; Code: $ED3C), (Caption: 'SkipForward30'; Code: $ED3D), (Caption: 'TreeFolderFolder'; Code: $ED41),
    (Caption: 'TreeFolderFolderFill'; Code: $ED42), (Caption: 'TreeFolderFolderOpen'; Code: $ED43),
    (Caption: 'TreeFolderFolderOpenFill'; Code: $ED44), (Caption: 'MultimediaDMP'; Code: $ED47),
    (Caption: 'KeyboardOneHanded'; Code: $ED4C), (Caption: 'Narrator'; Code: $ED4D), (Caption: 'EmojiTabPeople'; Code: $ED53),
    (Caption: 'EmojiTabSmilesAnimals'; Code: $ED54), (Caption: 'EmojiTabCelebrationObjects'; Code: $ED55),
    (Caption: 'EmojiTabFoodPlants'; Code: $ED56), (Caption: 'EmojiTabTransitPlaces'; Code: $ED57),
    (Caption: 'EmojiTabSymbols'; Code: $ED58), (Caption: 'EmojiTabTextSmiles'; Code: $ED59),
    (Caption: 'EmojiTabFavorites'; Code: $ED5A), (Caption: 'EmojiSwatch'; Code: $ED5B), (Caption: 'ConnectApp'; Code: $ED5C),
    (Caption: 'CompanionDeviceFramework'; Code: $ED5D), (Caption: 'Ruler'; Code: $ED5E),
    (Caption: 'FingerInking'; Code: $ED5F), (Caption: 'StrokeErase'; Code: $ED60), (Caption: 'PointErase'; Code: $ED61),
    (Caption: 'ClearAllInk'; Code: $ED62), (Caption: 'Pencil'; Code: $ED63), (Caption: 'Marker'; Code: $ED64),
    (Caption: 'InkingCaret'; Code: $ED65), (Caption: 'InkingColorOutline'; Code: $ED66),
    (Caption: 'InkingColorFill'; Code: $ED67), (Caption: 'HardDrive'; Code: $EDA2), (Caption: 'NetworkAdapter'; Code: $EDA3),
    (Caption: 'Touchscreen'; Code: $EDA4), (Caption: 'NetworkPrinter'; Code: $EDA5), (Caption: 'CloudPrinter'; Code: $EDA6),
    (Caption: 'KeyboardShortcut'; Code: $EDA7), (Caption: 'BrushSize'; Code: $EDA8), (Caption: 'NarratorForward'; Code: $EDA9),
    (Caption: 'NarratorForwardMirrored'; Code: $EDAA), (Caption: 'SyncBadge12'; Code: $EDAB),
    (Caption: 'RingerBadge12'; Code: $EDAC), (Caption: 'AsteriskBadge12'; Code: $EDAD), (Caption: 'ErrorBadge12'; Code: $EDAE),
    (Caption: 'CircleRingBadge12'; Code: $EDAF), (Caption: 'CircleFillBadge12'; Code: $EDB0),
    (Caption: 'ImportantBadge12'; Code: $EDB1), (Caption: 'MailBadge12'; Code: $EDB3), (Caption: 'PauseBadge12'; Code: $EDB4),
    (Caption: 'PlayBadge12'; Code: $EDB5), (Caption: 'PenWorkspace'; Code: $EDC6), (Caption: 'CaretRight8'; Code: $EDD6),
    (Caption: 'CaretLeftSolid8'; Code: $EDD9), (Caption: 'CaretRightSolid8'; Code: $EDDA),
    (Caption: 'CaretUpSolid8'; Code: $EDDB), (Caption: 'CaretDownSolid8'; Code: $EDDC), (Caption: 'Export'; Code: $EDE1),
    (Caption: 'ExportMirrored'; Code: $EDE2), (Caption: 'ButtonMenu'; Code: $EDE3), (Caption: 'CloudSeach'; Code: $EDE4),
    (Caption: 'PinyinIMELogo'; Code: $EDE5), (Caption: 'CalligraphyPen'; Code: $EDFB), (Caption: 'ReplyMirrored'; Code: $EE35),
    (Caption: 'LockscreenDesktop'; Code: $EE3F), (Caption: 'TaskViewSettings'; Code: $EE40), (Caption: 'Play36'; Code: $EE4A),
    (Caption: 'PenPalette'; Code: $EE56), (Caption: 'GuestUser'; Code: $EE57), (Caption: 'SettingsBattery'; Code: $EE63),
    (Caption: 'TaskbarPhone'; Code: $EE64), (Caption: 'LockScreenGlance'; Code: $EE65), (Caption: 'GenericScan'; Code: $EE6F),
    (Caption: 'ImageExport'; Code: $EE71), (Caption: 'WifiEthernet'; Code: $EE77), (Caption: 'ActionCenterQuiet'; Code: $EE79),
    (Caption: 'ActionCenterQuietNotification'; Code: $EE7A), (Caption: 'TrackersMirrored'; Code: $EE92),
    (Caption: 'DateTimeMirrored'; Code: $EE93), (Caption: 'Wheel'; Code: $EE94), (Caption: 'VirtualMachineGroup'; Code: $EEA3),
    (Caption: 'ButtonView2'; Code: $EECA), (Caption: 'PenWorkspaceMirrored'; Code: $EF15),
    (Caption: 'PenPaletteMirrored'; Code: $EF16), (Caption: 'StrokeEraseMirrored'; Code: $EF17),
    (Caption: 'PointEraseMirrored'; Code: $EF18), (Caption: 'ClearAllInkMirrored'; Code: $EF19),
    (Caption: 'BackgroundToggle'; Code: $EF1F), (Caption: 'Marquee'; Code: $EF20),
    (Caption: 'ChromeCloseContrast'; Code: $EF2C), (Caption: 'ChromeMinimizeContrast'; Code: $EF2D),
    (Caption: 'ChromeMaximizeContrast'; Code: $EF2E), (Caption: 'ChromeRestoreContrast'; Code: $EF2F),
    (Caption: 'TrafficLight'; Code: $EF31), (Caption: 'Replay'; Code: $EF3B), (Caption: 'Eyedropper'; Code: $EF3C),
    (Caption: 'LineDisplay'; Code: $EF3D), (Caption: 'PINPad'; Code: $EF3E), (Caption: 'SignatureCapture'; Code: $EF3F),
    (Caption: 'ChipCardCreditCardReader'; Code: $EF40), (Caption: 'PlayerSettings'; Code: $EF58),
    (Caption: 'LandscapeOrientation'; Code: $EF6B), (Caption: 'Flow'; Code: $EF90), (Caption: 'Touchpad'; Code: $EFA5),
    (Caption: 'Speech'; Code: $EFA9), (Caption: 'KnowledgeArticle'; Code: $F000), (Caption: 'Relationship'; Code: $F003),
    (Caption: 'DefaultAPN'; Code: $F080), (Caption: 'UserAPN'; Code: $F081), (Caption: 'DoublePinyin'; Code: $F085),
    (Caption: 'BlueLight'; Code: $F08C), (Caption: 'ButtonA'; Code: $F093), (Caption: 'ButtonB'; Code: $F094),
    (Caption: 'ButtonY'; Code: $F095), (Caption: 'ButtonX'; Code: $F096), (Caption: 'ArrowUp8'; Code: $F0AD),
    (Caption: 'ArrowDown8'; Code: $F0AE), (Caption: 'ArrowRight8'; Code: $F0AF), (Caption: 'ArrowLeft8'; Code: $F0B0),
    (Caption: 'QuarentinedItems'; Code: $F0B2), (Caption: 'QuarentinedItemsMirrored'; Code: $F0B3),
    (Caption: 'Protractor'; Code: $F0B4), (Caption: 'ChecklistMirrored'; Code: $F0B5), (Caption: 'StatusCircle7'; Code: $F0B6),
    (Caption: 'StatusCheckmark7'; Code: $F0B7), (Caption: 'StatusErrorCircle7'; Code: $F0B8),
    (Caption: 'Connected'; Code: $F0B9), (Caption: 'PencilFill'; Code: $F0C6), (Caption: 'CalligraphyFill'; Code: $F0C7),
    (Caption: 'QuarterStarLeft'; Code: $F0CA), (Caption: 'QuarterStarRight'; Code: $F0CB),
    (Caption: 'ThreeQuarterStarLeft'; Code: $F0CC), (Caption: 'ThreeQuarterStarRight'; Code: $F0CD),
    (Caption: 'QuietHoursBadge12'; Code: $F0CE), (Caption: 'BackMirrored'; Code: $F0D2),
    (Caption: 'ForwardMirrored'; Code: $F0D3), (Caption: 'ChromeBackContrast'; Code: $F0D5),
    (Caption: 'ChromeBackContrastMirrored'; Code: $F0D6), (Caption: 'ChromeBackToWindowContrast'; Code: $F0D7),
    (Caption: 'ChromeFullScreenContrast'; Code: $F0D8), (Caption: 'GridView'; Code: $F0E2),
    (Caption: 'ClipboardList'; Code: $F0E3), (Caption: 'ClipboardListMirrored'; Code: $F0E4),
    (Caption: 'OutlineQuarterStarLeft'; Code: $F0E5), (Caption: 'OutlineQuarterStarRight'; Code: $F0E6),
    (Caption: 'OutlineHalfStarLeft'; Code: $F0E7), (Caption: 'OutlineHalfStarRight'; Code: $F0E8),
    (Caption: 'OutlineThreeQuarterStarLeft'; Code: $F0E9), (Caption: 'OutlineThreeQuarterStarRight'; Code: $F0EA),
    (Caption: 'SpatialVolume0'; Code: $F0EB), (Caption: 'SpatialVolume1'; Code: $F0EC),
    (Caption: 'SpatialVolume2'; Code: $F0ED), (Caption: 'SpatialVolume3'; Code: $F0EE),
    (Caption: 'OutlineStarLeftHalf'; Code: $F0F7), (Caption: 'OutlineStarRightHalf'; Code: $F0F8),
    (Caption: 'ChromeAnnotateContrast'; Code: $F0F9), (Caption: 'DefenderBadge12'; Code: $F0FB),
    (Caption: 'DetachablePC'; Code: $F103), (Caption: 'LeftStick'; Code: $F108), (Caption: 'RightStick'; Code: $F109),
    (Caption: 'TriggerLeft'; Code: $F10A), (Caption: 'TriggerRight'; Code: $F10B), (Caption: 'BumperLeft'; Code: $F10C),
    (Caption: 'BumperRight'; Code: $F10D), (Caption: 'Dpad'; Code: $F10E), (Caption: 'EnglishPunctuation'; Code: $F110),
    (Caption: 'ChinesePunctuation'; Code: $F111), (Caption: 'HMD'; Code: $F119), (Caption: 'CtrlSpatialRight'; Code: $F11B),
    (Caption: 'PaginationDotOutline10'; Code: $F126), (Caption: 'PaginationDotSolid10'; Code: $F127),
    (Caption: 'StrokeErase2'; Code: $F128), (Caption: 'SmallErase'; Code: $F129), (Caption: 'LargeErase'; Code: $F12A),
    (Caption: 'FolderHorizontal'; Code: $F12B), (Caption: 'MicrophoneListening'; Code: $F12E),
    (Caption: 'StatusExclamationCircle7'; Code: $F12F), (Caption: 'Video360'; Code: $F131),
    (Caption: 'GiftboxOpen'; Code: $F133), (Caption: 'StatusCircleOuter'; Code: $F136),
    (Caption: 'StatusCircleInner'; Code: $F137), (Caption: 'StatusCircleRing'; Code: $F138),
    (Caption: 'StatusTriangleOuter'; Code: $F139), (Caption: 'StatusTriangleInner'; Code: $F13A),
    (Caption: 'StatusTriangleExclamation'; Code: $F13B), (Caption: 'StatusCircleExclamation'; Code: $F13C),
    (Caption: 'StatusCircleErrorX'; Code: $F13D), (Caption: 'StatusCircleCheckmark'; Code: $F13E),
    (Caption: 'StatusCircleInfo'; Code: $F13F), (Caption: 'StatusCircleBlock'; Code: $F140),
    (Caption: 'StatusCircleBlock2'; Code: $F141), (Caption: 'StatusCircleQuestionMark'; Code: $F142),
    (Caption: 'StatusCircleSync'; Code: $F143), (Caption: 'Dial1'; Code: $F146), (Caption: 'Dial2'; Code: $F147),
    (Caption: 'Dial3'; Code: $F148), (Caption: 'Dial4'; Code: $F149), (Caption: 'Dial5'; Code: $F14A),
    (Caption: 'Dial6'; Code: $F14B), (Caption: 'Dial7'; Code: $F14C), (Caption: 'Dial8'; Code: $F14D),
    (Caption: 'Dial9'; Code: $F14E), (Caption: 'Dial10'; Code: $F14F), (Caption: 'Dial11'; Code: $F150),
    (Caption: 'Dial12'; Code: $F151), (Caption: 'Dial13'; Code: $F152), (Caption: 'Dial14'; Code: $F153),
    (Caption: 'Dial15'; Code: $F154), (Caption: 'Dial16'; Code: $F155), (Caption: 'DialShape1'; Code: $F156),
    (Caption: 'DialShape2'; Code: $F157), (Caption: 'DialShape3'; Code: $F158), (Caption: 'DialShape4'; Code: $F159),
    (Caption: 'TollSolid'; Code: $F161), (Caption: 'TrafficCongestionSolid'; Code: $F163),
    (Caption: 'ExploreContentSingle'; Code: $F164), (Caption: 'CollapseContent'; Code: $F165),
    (Caption: 'CollapseContentSingle'; Code: $F166), (Caption: 'InfoSolid'; Code: $F167), (Caption: 'GroupList'; Code: $F168),
    (Caption: 'CaretBottomRightSolidCenter8'; Code: $F169), (Caption: 'ProgressRingDots'; Code: $F16A),
    (Caption: 'Checkbox14'; Code: $F16B), (Caption: 'CheckboxComposite14'; Code: $F16C),
    (Caption: 'CheckboxIndeterminateCombo14'; Code: $F16D), (Caption: 'CheckboxIndeterminateCombo'; Code: $F16E),
    (Caption: 'StatusPause7'; Code: $F175), (Caption: 'CharacterAppearance'; Code: $F17F), (Caption: 'Lexicon'; Code: $F180),
    (Caption: 'ScreenTime'; Code: $F182), (Caption: 'HeadlessDevice'; Code: $F191), (Caption: 'NetworkSharing'; Code: $F193),
    (Caption: 'EyeGaze'; Code: $F19D), (Caption: 'WindowsInsider'; Code: $F1AD), (Caption: 'ChromeSwitch'; Code: $F1CB),
    (Caption: 'ChromeSwitchContast'; Code: $F1CC), (Caption: 'StatusCheckmark'; Code: $F1D8),
    (Caption: 'StatusCheckmarkLeft'; Code: $F1D9), (Caption: 'KeyboardLeftAligned'; Code: $F20C),
    (Caption: 'KeyboardRightAligned'; Code: $F20D), (Caption: 'KeyboardSettings'; Code: $F210),
    (Caption: 'NetworkPhysical'; Code: $F211), (Caption: 'IOT'; Code: $F22C), (Caption: 'UnknownMirrored'; Code: $F22E),
    (Caption: 'ViewDashboard'; Code: $F246), (Caption: 'ExploitProtectionSettings'; Code: $F259),
    (Caption: 'KeyboardNarrow'; Code: $F260), (Caption: 'Keyboard12Key'; Code: $F261), (Caption: 'KeyboardDock'; Code: $F26B),
    (Caption: 'KeyboardUndock'; Code: $F26C), (Caption: 'KeyboardLeftDock'; Code: $F26D),
    (Caption: 'KeyboardRightDock'; Code: $F26E), (Caption: 'Ear'; Code: $F270), (Caption: 'PointerHand'; Code: $F271),
    (Caption: 'Bullseye'; Code: $F272), (Caption: 'LocaleLanguage'; Code: $F2B7),
    (Caption: 'PassiveAuthentication'; Code: $F32A), (Caption: 'NetworkOffline'; Code: $F384),
    (Caption: 'NetworkConnected'; Code: $F385), (Caption: 'NetworkConnectedCheckmark'; Code: $F386),
    (Caption: 'SignOut'; Code: $F3B1), (Caption: 'StatusInfo'; Code: $F3CC), (Caption: 'StatusInfoLeft'; Code: $F3CD),
    (Caption: 'NearbySharing'; Code: $F3E2), (Caption: 'CtrlSpatialLeft'; Code: $F3E7),
    (Caption: 'InteractiveDashboard'; Code: $F404), (Caption: 'ClippingTool'; Code: $F406),
    (Caption: 'RectangularClipping'; Code: $F407), (Caption: 'FreeFormClipping'; Code: $F408),
    (Caption: 'CopyTo'; Code: $F413), (Caption: 'DynamicLock'; Code: $F439), (Caption: 'PenTips'; Code: $F45E),
    (Caption: 'PenTipsMirrored'; Code: $F45F), (Caption: 'HWPJoin'; Code: $F460), (Caption: 'HWPInsert'; Code: $F461),
    (Caption: 'HWPStrikeThrough'; Code: $F462), (Caption: 'HWPScratchOut'; Code: $F463), (Caption: 'HWPSplit'; Code: $F464),
    (Caption: 'HWPNewLine'; Code: $F465), (Caption: 'HWPOverwrite'; Code: $F466), (Caption: 'MobWifiWarning1'; Code: $F473),
    (Caption: 'MobWifiWarning2'; Code: $F474), (Caption: 'MobWifiWarning3'; Code: $F475),
    (Caption: 'MobWifiWarning4'; Code: $F476), (Caption: 'Globe2'; Code: $F49A), (Caption: 'GIF'; Code: $F4A9),
    (Caption: 'Sticker2'; Code: $F4AA), (Caption: 'SurfaceHubSelected'; Code: $F4BE),
    (Caption: 'HoloLensSelected'; Code: $F4BF), (Caption: 'Earbud'; Code: $F4C0), (Caption: 'MixVolumes'; Code: $F4C3),
    (Caption: 'Safe'; Code: $F540), (Caption: 'LaptopSecure'; Code: $F552), (Caption: 'PrintDefault'; Code: $F56D),
    (Caption: 'PageMirrored'; Code: $F56E), (Caption: 'LandscapeOrientationMirrored'; Code: $F56F),
    (Caption: 'ColorOff'; Code: $F570), (Caption: 'PrintAllPages'; Code: $F571), (Caption: 'PrintCustomRange'; Code: $F572),
    (Caption: 'PageMarginPortraitNarrow'; Code: $F573), (Caption: 'PageMarginPortraitNormal'; Code: $F574),
    (Caption: 'PageMarginPortraitModerate'; Code: $F575), (Caption: 'PageMarginPortraitWide'; Code: $F576),
    (Caption: 'PageMarginLandscapeNarrow'; Code: $F577), (Caption: 'PageMarginLandscapeNormal'; Code: $F578),
    (Caption: 'PageMarginLandscapeModerate'; Code: $F579), (Caption: 'PageMarginLandscapeWide'; Code: $F57A),
    (Caption: 'CollateLandscape'; Code: $F57B), (Caption: 'CollatePortrait'; Code: $F57C),
    (Caption: 'CollatePortraitSeparated'; Code: $F57D), (Caption: 'DuplexLandscapeOneSided'; Code: $F57E),
    (Caption: 'DuplexLandscapeOneSidedMirrored'; Code: $F57F), (Caption: 'DuplexLandscapeTwoSidedLongEdge'; Code: $F580),
    (Caption: 'DuplexLandscapeTwoSidedLongEdgeMirrored'; Code: $F581),
    (Caption: 'DuplexLandscapeTwoSidedShortEdge'; Code: $F582),
    (Caption: 'DuplexLandscapeTwoSidedShortEdgeMirrored'; Code: $F583), (Caption: 'DuplexPortraitOneSided'; Code: $F584),
    (Caption: 'DuplexPortraitOneSidedMirrored'; Code: $F585), (Caption: 'DuplexPortraitTwoSidedLongEdge'; Code: $F586),
    (Caption: 'DuplexPortraitTwoSidedLongEdgeMirrored'; Code: $F587),
    (Caption: 'DuplexPortraitTwoSidedShortEdge'; Code: $F588),
    (Caption: 'DuplexPortraitTwoSidedShortEdgeMirrored'; Code: $F589), (Caption: 'PPSOneLandscape'; Code: $F58A),
    (Caption: 'PPSTwoLandscape'; Code: $F58B), (Caption: 'PPSTwoPortrait'; Code: $F58C),
    (Caption: 'PPSFourLandscape'; Code: $F58D), (Caption: 'PPSFourPortrait'; Code: $F58E),
    (Caption: 'HolePunchOff'; Code: $F58F), (Caption: 'HolePunchPortraitLeft'; Code: $F590),
    (Caption: 'HolePunchPortraitRight'; Code: $F591), (Caption: 'HolePunchPortraitTop'; Code: $F592),
    (Caption: 'HolePunchPortraitBottom'; Code: $F593), (Caption: 'HolePunchLandscapeLeft'; Code: $F594),
    (Caption: 'HolePunchLandscapeRight'; Code: $F595), (Caption: 'HolePunchLandscapeTop'; Code: $F596),
    (Caption: 'HolePunchLandscapeBottom'; Code: $F597), (Caption: 'StaplingOff'; Code: $F598),
    (Caption: 'StaplingPortraitTopLeft'; Code: $F599), (Caption: 'StaplingPortraitTopRight'; Code: $F59A),
    (Caption: 'StaplingPortraitBottomRight'; Code: $F59B), (Caption: 'StaplingPortraitTwoLeft'; Code: $F59C),
    (Caption: 'StaplingPortraitTwoRight'; Code: $F59D), (Caption: 'StaplingPortraitTwoTop'; Code: $F59E),
    (Caption: 'StaplingPortraitTwoBottom'; Code: $F59F), (Caption: 'StaplingPortraitBookBinding'; Code: $F5A0),
    (Caption: 'StaplingLandscapeTopLeft'; Code: $F5A1), (Caption: 'StaplingLandscapeTopRight'; Code: $F5A2),
    (Caption: 'StaplingLandscapeBottomLeft'; Code: $F5A3), (Caption: 'StaplingLandscapeBottomRight'; Code: $F5A4),
    (Caption: 'StaplingLandscapeTwoLeft'; Code: $F5A5), (Caption: 'StaplingLandscapeTwoRight'; Code: $F5A6),
    (Caption: 'StaplingLandscapeTwoTop'; Code: $F5A7), (Caption: 'StaplingLandscapeTwoBottom'; Code: $F5A8),
    (Caption: 'StaplingLandscapeBookBinding'; Code: $F5A9), (Caption: 'StatusDataTransferRoaming'; Code: $F5AA),
    (Caption: 'MobSIMError'; Code: $F5AB), (Caption: 'CollateLandscapeSeparated'; Code: $F5AC),
    (Caption: 'PPSOnePortrait'; Code: $F5AD), (Caption: 'StaplingPortraitBottomLeft'; Code: $F5AE),
    (Caption: 'PlaySolid'; Code: $F5B0), (Caption: 'RepeatOff'; Code: $F5E7), (Caption: 'Set'; Code: $F5ED),
    (Caption: 'SetSolid'; Code: $F5EE), (Caption: 'FuzzyReading'; Code: $F5EF), (Caption: 'VerticalBattery0'; Code: $F5F2),
    (Caption: 'VerticalBattery1'; Code: $F5F3), (Caption: 'VerticalBattery2'; Code: $F5F4),
    (Caption: 'VerticalBattery3'; Code: $F5F5), (Caption: 'VerticalBattery4'; Code: $F5F6),
    (Caption: 'VerticalBattery5'; Code: $F5F7), (Caption: 'VerticalBattery6'; Code: $F5F8),
    (Caption: 'VerticalBattery7'; Code: $F5F9), (Caption: 'VerticalBattery8'; Code: $F5FA),
    (Caption: 'VerticalBattery9'; Code: $F5FB), (Caption: 'VerticalBattery10'; Code: $F5FC),
    (Caption: 'VerticalBatteryCharging0'; Code: $F5FD), (Caption: 'VerticalBatteryCharging1'; Code: $F5FE),
    (Caption: 'VerticalBatteryCharging2'; Code: $F5FF), (Caption: 'VerticalBatteryCharging3'; Code: $F600),
    (Caption: 'VerticalBatteryCharging4'; Code: $F601), (Caption: 'VerticalBatteryCharging5'; Code: $F602),
    (Caption: 'VerticalBatteryCharging6'; Code: $F603), (Caption: 'VerticalBatteryCharging7'; Code: $F604),
    (Caption: 'VerticalBatteryCharging8'; Code: $F605), (Caption: 'VerticalBatteryCharging9'; Code: $F606),
    (Caption: 'VerticalBatteryCharging10'; Code: $F607), (Caption: 'VerticalBatteryUnknown'; Code: $F608),
    (Caption: 'DoublePortrait'; Code: $F614), (Caption: 'DoubleLandscape'; Code: $F615),
    (Caption: 'SinglePortrait'; Code: $F616), (Caption: 'SingleLandscape'; Code: $F617), (Caption: 'SIMError'; Code: $F618),
    (Caption: 'SIMMissing'; Code: $F619), (Caption: 'SIMLock'; Code: $F61A), (Caption: 'eSIM'; Code: $F61B),
    (Caption: 'eSIMNoProfile'; Code: $F61C), (Caption: 'eSIMLocked'; Code: $F61D), (Caption: 'eSIMBusy'; Code: $F61E),
    (Caption: 'NoiseCancelation'; Code: $F61F), (Caption: 'NoiseCancelationOff'; Code: $F620),
    (Caption: 'MusicSharing'; Code: $F623), (Caption: 'MusicSharingOff'; Code: $F624),
    (Caption: 'CircleShapeSolid'; Code: $F63C), (Caption: 'CHTLanguageBar'; Code: $F69E),
    (Caption: 'EmojiTabMoreSymbols'; Code: $F6BA), (Caption: 'WebSearch'; Code: $F6FA), (Caption: 'Kiosk'; Code: $F712),
    (Caption: 'RTTLogo'; Code: $F714), (Caption: 'VoiceCall'; Code: $F715), (Caption: 'GoToMessage'; Code: $F716),
    (Caption: 'ReturnToCall'; Code: $F71A), (Caption: 'StartPresenting'; Code: $F71C),
    (Caption: 'StopPresenting'; Code: $F71D), (Caption: 'ProductivityMode'; Code: $F71E),
    (Caption: 'SetHistoryStatus'; Code: $F738), (Caption: 'SetHistoryStatus2'; Code: $F739),
    (Caption: 'Keyboardsettings20'; Code: $F73D), (Caption: 'OneHandedRight20'; Code: $F73E),
    (Caption: 'OneHandedLeft20'; Code: $F73F), (Caption: 'Split20'; Code: $F740), (Caption: 'Full20'; Code: $F741),
    (Caption: 'Handwriting20'; Code: $F742), (Caption: 'CheveronLeft20'; Code: $F743),
    (Caption: 'CheveronLeft32'; Code: $F744), (Caption: 'CheveronRight20'; Code: $F745),
    (Caption: 'CheveronRight32'; Code: $F746), (Caption: 'MicOff2'; Code: $F781),
    (Caption: 'DeliveryOptimization'; Code: $F785), (Caption: 'CancelMedium'; Code: $F78A),
    (Caption: 'SearchMedium'; Code: $F78B), (Caption: 'AcceptMedium'; Code: $F78C),
    (Caption: 'RevealPasswordMedium'; Code: $F78D), (Caption: 'DeleteWord'; Code: $F7AD),
    (Caption: 'DeleteWordFill'; Code: $F7AE), (Caption: 'DeleteLines'; Code: $F7AF), (Caption: 'DeleteLinesFill'; Code: $F7B0),
    (Caption: 'InstertWords'; Code: $F7B1), (Caption: 'InstertWordsFill'; Code: $F7B2), (Caption: 'JoinWords'; Code: $F7B3),
    (Caption: 'JoinWordsFill'; Code: $F7B4), (Caption: 'OverwriteWords'; Code: $F7B5),
    (Caption: 'OverwriteWordsFill'; Code: $F7B6), (Caption: 'AddNewLine'; Code: $F7B7),
    (Caption: 'AddNewLineFill'; Code: $F7B8), (Caption: 'OverwriteWordsKorean'; Code: $F7B9),
    (Caption: 'OverwriteWordsFillKorean'; Code: $F7BA), (Caption: 'EducationIcon'; Code: $F7BB),
    (Caption: 'WindowSnipping'; Code: $F7ED), (Caption: 'VideoCapture'; Code: $F7EE), (Caption: 'StatusSecured'; Code: $F809),
    (Caption: 'NarratorApp'; Code: $F83B), (Caption: 'PowerButtonUpdate'; Code: $F83D),
    (Caption: 'RestartUpdate'; Code: $F83E), (Caption: 'UpdateStatusDot'; Code: $F83F), (Caption: 'Eject'; Code: $F847));

{ a memory DC with the font chosen, its em as large as the font's own units; 0 when Windows does not have the font
  (it would give another one instead) }
function OpenIconFont(const AFamily: string; out AFont, AOldFont: HGDIOBJ): HDC;
begin
  Result := CreateCompatibleDC(0);
  if Result = 0 then
  begin
    Exit;
  end;

  AFont := CreateFont(-TSystemIcons.ViewBox, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_TT_ONLY_PRECIS,
    CLIP_DEFAULT_PRECIS, DEFAULT_QUALITY, DEFAULT_PITCH, PChar(AFamily));
  AOldFont := SelectObject(Result, AFont);

  var Face: array[0..LF_FACESIZE - 1] of Char;
  Face[0] := #0;
  GetTextFace(Result, LF_FACESIZE, @Face[0]);
  if not SameText(string(PChar(@Face[0])), AFamily) then
  begin
    SelectObject(Result, AOldFont);
    DeleteObject(AFont);
    DeleteDC(Result);
    Result := 0;
  end;
end;

procedure CloseIconFont(ADC: HDC; AFont, AOldFont: HGDIOBJ);
begin
  SelectObject(ADC, AOldFont);
  DeleteObject(AFont);
  DeleteDC(ADC);
end;

{ what GetGlyphOutline gives (TrueType contours, y upwards from the baseline) as SVG path data, y downwards from
  the top of the square }
function PathOfContours(const AOutline: TBytes; AAscent: Integer): string;
var
  Path: TStringBuilder;

  function Coordinate(const AValue: FIXED): Double;
  begin
    Result := AValue.value + AValue.fract / 65536;
  end;

  procedure Add(ACommand: Char; AX, AY: Double);
  begin
    Path.Append(ACommand);
    Path.Append(FloatToStr(AX, TFormatSettings.Invariant));
    Path.Append(' ');
    Path.Append(FloatToStr(AAscent - AY, TFormatSettings.Invariant));
  end;

begin
  Path := TStringBuilder.Create;
  try
    var Position := 0;
    while Position + SizeOf(TTPOLYGONHEADER) <= Length(AOutline) do
    begin
      var Header := PTTPolygonHeader(@AOutline[Position]);
      var ContourEnd := Position + Integer(Header^.cb);
      if (Header^.cb < SizeOf(TTPOLYGONHEADER)) or (ContourEnd > Length(AOutline)) then
      begin
        Break;
      end;

      Add('M', Coordinate(Header^.pfxStart.x), Coordinate(Header^.pfxStart.y));
      Inc(Position, SizeOf(TTPOLYGONHEADER));

      while Position < ContourEnd do
      begin
        var CurveKind := PWord(@AOutline[Position])^;
        var PointCount := PWord(@AOutline[Position + 2])^;
        var PointsAt := Position + 4;

        for var I := 0 to PointCount - 1 do
        begin
          var Point := PPointFX(@AOutline[PointsAt + I * SizeOf(POINTFX)])^;
          var X := Coordinate(Point.x);
          var Y := Coordinate(Point.y);

          if CurveKind = TT_PRIM_LINE then
          begin
            Add('L', X, Y);
            Continue;
          end;

          { a spline: every point but the last is a control point, and a curve ends halfway to the next one -
            the last curve at the last point }
          if I = PointCount - 1 then
          begin
            Break;
          end;

          var Next := PPointFX(@AOutline[PointsAt + (I + 1) * SizeOf(POINTFX)])^;
          var EndX := Coordinate(Next.x);
          var EndY := Coordinate(Next.y);
          if I < PointCount - 2 then
          begin
            EndX := (X + EndX) / 2;
            EndY := (Y + EndY) / 2;
          end;

          Add('Q', X, Y);
          Add(' ', EndX, EndY);
        end;

        Position := PointsAt + PointCount * SizeOf(POINTFX);
      end;

      Path.Append('Z');
      Position := ContourEnd;
    end;

    Result := Path.ToString;
  finally
    Path.Free;
  end;
end;

{$REGION 'TSystemIcons'}
class destructor TSystemIcons.Destroy;
begin
  FreeAndNil(FCodes);
  FreeAndNil(FMissing);
end;

class function TSystemIcons.CodeOf(const AName: string): Word;
begin
  if FCodes = nil then
  begin
    FCodes := TDictionary<string, Word>.Create(Length(SystemIconList));
    for var I := 0 to High(SystemIconList) do
    begin
      FCodes.AddOrSetValue(LowerCase(SystemIconList[I].Caption), SystemIconList[I].Code);
    end;
  end;

  if FCodes.TryGetValue(LowerCase(AName), Result) then
  begin
    Exit;
  end;

  { the names first: Cafe is one }
  Result := 0;
  var Code := 0;
  if (Length(AName) = 4) and TryStrToInt('$' + AName, Code) then
  begin
    Result := Word(Code);
  end;
end;

class function TSystemIcons.Text(const AName: string): string;
begin
  var Code := CodeOf(AName);
  Result := if Code = 0 then '' else string(Char(Code));
end;

class function TSystemIcons.FontFamily: string;
begin
  if FFontFamily = '' then
  begin
    FFontFamily := IconFonts[High(IconFonts)];
    for var I := 0 to High(IconFonts) do
    begin
      var Font, OldFont: HGDIOBJ;
      var DC := OpenIconFont(IconFonts[I], Font, OldFont);
      if DC <> 0 then
      begin
        CloseIconFont(DC, Font, OldFont);
        FFontFamily := IconFonts[I];
        Break;
      end;
    end;
  end;

  Result := FFontFamily;
end;

class function TSystemIcons.Names: TArray<string>;
begin
  SetLength(Result, Length(SystemIconList));
  for var I := 0 to High(SystemIconList) do
  begin
    Result[I] := SystemIconList[I].Caption;
  end;

  TArray.Sort<string>(Result);
end;

class function TSystemIcons.OutlineIn(const AFamily: string; ACode: Word; out APathData: string): Boolean;
begin
  APathData := '';
  Result := False;

  var Font, OldFont: HGDIOBJ;
  var DC := OpenIconFont(AFamily, Font, OldFont);
  if DC = 0 then
  begin
    Exit;
  end;

  try
    { a character the font does not have would come as its empty box }
    var Character: array[0..1] of Char;
    Character[0] := Char(ACode);
    Character[1] := #0;
    var Glyph: Word := 0;
    if (GetGlyphIndices(DC, @Character[0], 1, @Glyph, GGI_MARK_NONEXISTING_GLYPHS) = GDI_ERROR) or (Glyph = $FFFF) then
    begin
      Exit;
    end;

    var Metrics: TTextMetric;
    if not GetTextMetrics(DC, Metrics) then
    begin
      Exit;
    end;

    var Upright := Default(MAT2);
    Upright.eM11.value := 1;
    Upright.eM22.value := 1;

    var GlyphSize: GLYPHMETRICS;
    var Size := GetGlyphOutline(DC, ACode, GGO_NATIVE or GGO_UNHINTED, GlyphSize, 0, nil, Upright);
    if (Size = GDI_ERROR) or (Size = 0) then
    begin
      Exit;
    end;

    var Outline: TBytes;
    SetLength(Outline, Size);
    if GetGlyphOutline(DC, ACode, GGO_NATIVE or GGO_UNHINTED, GlyphSize, Size, @Outline[0], Upright) = GDI_ERROR then
    begin
      Exit;
    end;

    APathData := PathOfContours(Outline, Metrics.tmAscent);
    Result := APathData <> '';
  finally
    CloseIconFont(DC, Font, OldFont);
  end;
end;

class function TSystemIcons.PathOf(const AIconName: string; out APathData: string): Boolean;
begin
  APathData := '';
  Result := False;
  if not SameText(Copy(AIconName, 1, Length(Prefix)), Prefix) then
  begin
    Exit;
  end;

  if (FMissing <> nil) and FMissing.ContainsKey(AIconName) then
  begin
    Exit;
  end;

  var Code := CodeOf(Copy(AIconName, Length(Prefix) + 1, MaxInt));
  if Code <> 0 then
  begin
    for var I := 0 to High(IconFonts) do
    begin
      if OutlineIn(IconFonts[I], Code, APathData) then
      begin
        Exit(True);
      end;
    end;
  end;

  if FMissing = nil then
  begin
    FMissing := TDictionary<string, Boolean>.Create;
  end;

  FMissing.AddOrSetValue(AIconName, True);
end;
{$ENDREGION}

end.
