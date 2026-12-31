/// <summary>
///   Windows system information queries, without using WMI.
///   Reads the OS, machine, CPU, memory, display, storage, network, printers, devices, power and installed list
///   directly from the Win32 API, SMBIOS and the registry.
/// </summary>
/// <remarks>
///   Warning: WMI is avoided not out of taste but because of measurement:
///   reading manufacturer, model, serial and BIOS with <c>Win32_ComputerSystem</c>+<c>Win32_BIOS</c> and with
///   <c>GetSystemFirmwareTable('RSMB')</c> and comparing them,
///   <para>the values are exactly the same and SMBIOS is far faster. Naturally: what that WMI provider does is
///   parse this very SMBIOS table, so WMI is a middle layer that returns the same values at a high cost.</para>
///   <para>In addition, WMI depends on the <c>Winmgmt</c> service and COM/DCOM, so it fails entirely if the
///   repository is corrupted or the service is off. This unit does not initialize COM (only the GPU query uses
///   DXGI, and that does not require an apartment either).</para>
///
///   Warning: no query raises an exception. Items that could not be read remain empty or 0: for system information
///   "may be absent" is normal, and it is often called when things are already bad, as in a crash report, so it
///   must not throw again there.
/// </remarks>
unit System.SysInfo;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows;
{$ENDREGION}

type
  /// <summary>Firmware type.</summary>
  TFirmwareType = (
    sfwUnknown,
    sfwBios,
    sfwUefi
  );

  /// <summary>Processor architecture.</summary>
  TCpuArch = (
    scaUnknown,
    scaX86,
    scaX64,
    scaArm,
    scaArm64
  );

  /// <summary>Logical drive type.</summary>
  TDriveKind = (
    sdkUnknown,
    sdkNoRoot,
    sdkRemovable,
    sdkFixed,
    sdkRemote,
    sdkCdRom,
    sdkRamDisk
  );

  /// <summary>Helper that turns a firmware type into a name to show on screen.</summary>
  TFirmwareTypeHelper = record helper for TFirmwareType
    /// <summary>Returns <c>Legacy BIOS</c>, <c>UEFI</c> or <c>'알 수 없음'</c> (unknown) according to the firmware
/// type.</summary>
    function ToString: string;
  end;

  /// <summary>Helper that turns a processor architecture into a name to show on screen.</summary>
  TCpuArchHelper = record helper for TCpuArch
    /// <summary>Returns the matching name among <c>x86</c>, <c>x64</c>, <c>ARM</c>, <c>ARM64</c>, and otherwise
/// <c>'알 수 없음'</c> (unknown).</summary>
    function ToString: string;
  end;

  /// <summary>Helper that turns a logical drive type into a name to show on screen.</summary>
  TDriveKindHelper = record helper for TDriveKind
    /// <summary>Returns the logical drive type as a name such as <c>'이동식'</c> (removable) or <c>'네트워크'</c>
/// (network). Returns <c>'루트 없음'</c> (no root) if there is no root, and <c>'알 수 없음'</c> (unknown) if it
/// cannot be classified.</summary>
    function ToString: string;
  end;

  /// <summary>Operating system information.</summary>
  TOsInfo = record
    MajorVersion: Cardinal;
    MinorVersion: Cardinal;
    BuildNumber: Cardinal;
    UpdateBuildRevision: Cardinal;
    ProductName: string;
    DisplayVersion: string;
    EditionId: string;
    RegisteredOrganization: string;
    RegisteredOwner: string;
    InstallDate: TDateTime;
    IsServer: Boolean;
    Is64Bit: Boolean;
    Firmware: TFirmwareType;
    SecureBoot: Boolean;
    UptimeMs: UInt64;
    /// <summary>Tells from the build number whether it is Windows 11.</summary>
    /// <remarks>
    ///   Warning: do not trust <c>ProductName</c>: even on a build 26200 (Windows 11 25H2) machine its value is
    ///   <c>"Windows 10 Pro for Workstations"</c>. Microsoft leaves the registry value as it is on Win11 too for
    ///   compatibility. Judge the version by the build number: 22000 or higher is Windows 11.
    /// </remarks>
    function IsWindows11: Boolean;
    /// <summary>Human-readable version string (e.g. <c>10.0.26200.9278</c>).</summary>
    function VersionText: string;
  end;

  /// <summary>Machine identity, all from the SMBIOS source.</summary>
  TMachineInfo = record
    Manufacturer: string;
    Model: string;
    Version: string;
    SerialNumber: string;
    Uuid: string;
    Sku: string;
    Family: string;
    BoardManufacturer: string;
    BoardProduct: string;
    BoardSerial: string;
    ChassisType: string;
    BiosVendor: string;
    BiosVersion: string;
    BiosDate: string;
    SmbiosVersion: string;
  end;

  /// <summary>CPU information.</summary>
  TCpuInfo = record
    Name: string;
    Vendor: string;
    Identifier: string;
    MHz: Cardinal;
    Arch: TCpuArch;
    LogicalCount: Cardinal;
    PhysicalCores: Cardinal;
    Sockets: Cardinal;
    NumaNodes: Cardinal;
    L1CacheKb: Cardinal;
    L2CacheKb: Cardinal;
    L3CacheKb: Cardinal;
    PageSize: Cardinal;
  end;

  /// <summary>One memory slot.</summary>
  TMemoryModule = record
    Locator: string;
    BankLocator: string;
    Manufacturer: string;
    PartNumber: string;
    SerialNumber: string;
    SizeMb: Cardinal;
    SpeedMts: Cardinal;
    FormFactor: string;
    MemoryType: string;
  end;

  /// <summary>Memory information.</summary>
  TMemoryInfo = record
    TotalPhysical: UInt64;
    AvailPhysical: UInt64;
    TotalVirtual: UInt64;
    AvailVirtual: UInt64;
    TotalPageFile: UInt64;
    AvailPageFile: UInt64;
    LoadPercent: Cardinal;
    /// <summary>
    ///   Warning: it can differ from <see cref="TotalPhysical"/>: this is the installed capacity, while that is the
    ///   capacity the OS can use. They differ by what an integrated GPU and the like take away
    ///   (32.0 GB installed / 27.7 GB usable).
    /// </summary>
    InstalledPhysical: UInt64;
    Modules: TArray<TMemoryModule>;
  end;

  /// <summary>Display adapter + current mode.</summary>
  TDisplayInfo = record
    DeviceName: string;
    AdapterName: string;
    IsPrimary: Boolean;
    Width: Cardinal;
    Height: Cardinal;
    RefreshHz: Cardinal;
    BitsPerPixel: Cardinal;
  end;

  /// <summary>GPU, from DXGI.</summary>
  TGpuInfo = record
    Description: string;
    VendorId: Cardinal;
    DeviceId: Cardinal;
    /// <summary>
    ///   Warning: WMI's <c>Win32_VideoController.AdapterRAM</c> is a uint32, so it is truncated above 4GB. DXGI uses
    ///   <c>SIZE_T</c> and does not have that problem.
    /// </summary>
    DedicatedVideoMemory: UInt64;
    DedicatedSystemMemory: UInt64;
    SharedSystemMemory: UInt64;
    IsSoftware: Boolean;
  end;

  /// <summary>Monitor, from EDID.</summary>
  TMonitorDetails = record
    DeviceId: string;
    ManufacturerCode: string;
    ProductCode: string;
    SerialNumber: string;
    Name: string;
    ManufactureYear: Cardinal;
    WidthMm: Cardinal;
    HeightMm: Cardinal;
    /// <summary>Diagonal in inches. Computed from the physical size in the EDID.</summary>
    function DiagonalInch: Double;
  end;

  /// <summary>Logical drive.</summary>
  TDriveInfo = record
    Root: string;
    Kind: TDriveKind;
    VolumeName: string;
    FileSystem: string;
    SerialNumber: Cardinal;
    TotalBytes: UInt64;
    FreeBytes: UInt64;
    IsReady: Boolean;
  end;

  /// <summary>Physical storage device.</summary>
  TStorageDeviceInfo = record
    Index: Cardinal;
    VendorId: string;
    ProductId: string;
    ProductRevision: string;
    SerialNumber: string;
    BusType: string;
    SizeBytes: UInt64;
    IsRemovable: Boolean;
  end;

  /// <summary>Network adapter.</summary>
  TNetAdapterInfo = record
    Name: string;
    FriendlyName: string;
    Description: string;
    MacAddress: string;
    IfType: Cardinal;
    IsUp: Boolean;
    IsLoopback: Boolean;
    TransmitSpeedBps: UInt64;
    ReceiveSpeedBps: UInt64;
    Mtu: Cardinal;
    IpAddresses: TArray<string>;
    Gateways: TArray<string>;
    DnsServers: TArray<string>;
    DnsSuffix: string;
  end;

  /// <summary>Printer.</summary>
  TPrinterInfo = record
    Name: string;
    DriverName: string;
    PortName: string;
    Location: string;
    Comment: string;
    IsDefault: Boolean;
    IsNetwork: Boolean;
    IsShared: Boolean;
    JobCount: Cardinal;
    StatusText: string;
  end;

  /// <summary>One device as seen in Device Manager.</summary>
  TDeviceInfo = record
    ClassName: string;
    Description: string;
    FriendlyName: string;
    Manufacturer: string;
    HardwareId: string;
    HasProblem: Boolean;
  end;

  /// <summary>Installed program.</summary>
  TInstalledProgram = record
    DisplayName: string;
    DisplayVersion: string;
    Publisher: string;
    InstallLocation: string;
    UninstallString: string;
    EstimatedSizeKb: Cardinal;
    InstallDate: string;
    IsPerUser: Boolean;
    Is32BitOn64: Boolean;
  end;

  /// <summary>Power and battery.</summary>
  TPowerInfo = record
    OnAcPower: Boolean;
    HasBattery: Boolean;
    BatteryPercent: Integer;
    BatterySecondsLeft: Integer;
    IsCharging: Boolean;
    IsSaverOn: Boolean;
  end;

  /// <summary>User, session, locale.</summary>
  TSessionInfo = record
    ComputerName: string;
    DnsDomain: string;
    UserName: string;
    UserDomain: string;
    LocaleName: string;
    TimeZoneName: string;
    TimeZoneBiasMinutes: Integer;
    SessionId: Cardinal;
    IsRemoteSession: Boolean;
    IsElevated: Boolean;
  end;

  /// <summary>The load at this very moment.</summary>
  TPerformanceInfo = record
    /// <summary>CPU usage (%) between this call and the previous one. 0 on the first call.</summary>
    CpuUsagePercent: Double;
    ProcessCount: Cardinal;
    ThreadCount: Cardinal;
    HandleCount: Cardinal;
    CommitTotalBytes: UInt64;
    CommitLimitBytes: UInt64;
    KernelPagedBytes: UInt64;
    KernelNonPagedBytes: UInt64;
  end;

  /// <summary>A connected USB device or hub.</summary>
  TUsbDevice = record
    Name: string;
    Manufacturer: string;
    VendorId: Word;
    ProductId: Word;
    IsHub: Boolean;
    /// <summary>Depth in the tree. The root hub is 0.</summary>
    Level: Integer;
    /// <summary>Device Manager problem number (code 28 and so on). 0 if there is no problem.</summary>
    ProblemCode: Integer;
    /// <summary>Device instance path. It sometimes contains a serial number.</summary>
    InstanceId: string;
    /// <summary><c>InstanceId</c> of the hub it is plugged into. That of a root hub is a controller that is not in the
/// list.</summary>
    ParentId: string;
  end;

  /// <summary>State of a sound device.</summary>
  TAudioEndpointState = (
    asReady,
    /// <summary>Turned off in the Windows sound settings.</summary>
    asDisabled,
    /// <summary>Nothing is plugged into the jack.</summary>
    asUnplugged
  );

  /// <summary>A speaker or microphone.</summary>
  TAudioEndpoint = record
    Id: string;
    Name: string;
    /// <summary>Whether it is an input such as a microphone. If False, an output such as a speaker.</summary>
    IsInput: Boolean;
    /// <summary>Whether it is the Windows default device. There is one each for input and output.</summary>
    IsDefault: Boolean;
    State: TAudioEndpointState;
  end;

  /// <summary>What to put into <see cref="TSysInfo.ToJson"/>.</summary>
  TSysInfoPart = (
    sipOS,
    sipMachine,
    sipCpu,
    sipMemory,
    sipDisplay,
    sipStorage,
    sipNetwork,
    sipPrinters,
    sipDevices,
    sipPrograms,
    sipPower,
    sipSession,
    sipPerformance
  );
  TSysInfoParts = set of TSysInfoPart;

  /// <summary>
  ///   Reads system information. All are class methods and no instance is created.
  /// </summary>
  /// <remarks>
  ///   Warning: none of them raises an exception: what cannot be read stays empty.
  ///   Warning: the SMBIOS part of <see cref="Machine"/> and <see cref="Memory"/> is read only once and cached
  ///   (it does not change while the machine is running). The rest is read anew each time.
  /// </remarks>
  TSysInfo = class
  strict private
    class var FSmbiosRaw: TBytes;
    class var FSmbiosRead: Boolean;
    class var FSmbiosVersion: string;
    class var FLastIdle: UInt64;
    class var FLastKernel: UInt64;
    class var FLastUser: UInt64;
    class function  EnsureSmbios: Boolean; static;
    class function  ReadSmbiosLocked: Boolean; static;
    class function  SmbiosString(const AStringsAt: Integer; const AIndex: Byte): string; static;
    class procedure WalkSmbios(const AProc: TProc<Byte, Integer, Byte>); static;
  public
    /// <summary>Operating system information.</summary>
    class function OS: TOsInfo; static;

    /// <summary>Machine identity (SMBIOS).</summary>
    class function Machine: TMachineInfo; static;

    /// <summary>CPU information.</summary>
    class function Cpu: TCpuInfo; static;

    /// <summary>Memory information and slot list.</summary>
    class function Memory: TMemoryInfo; static;

    /// <summary>The displays attached to the desktop.</summary>
    class function Displays: TArray<TDisplayInfo>; static;

    /// <summary>GPU adapters (DXGI).</summary>
    class function Gpus: TArray<TGpuInfo>; static;

    /// <summary>Connected monitors (EDID).</summary>
    class function Monitors: TArray<TMonitorDetails>; static;

    /// <summary>Logical drives.</summary>
    class function Drives: TArray<TDriveInfo>; static;

    /// <summary>Physical storage devices.</summary>
    /// <remarks>Warning: opens <c>\\.\PhysicalDriveN</c> with access rights 0, so that the query works without
    ///   being an administrator.</remarks>
    class function StorageDevices: TArray<TStorageDeviceInfo>; static;

    /// <summary>Network adapters.</summary>
    class function NetAdapters: TArray<TNetAdapterInfo>; static;

    /// <summary>Installed printers.</summary>
    class function Printers: TArray<TPrinterInfo>; static;

    /// <summary>Devices as seen in Device Manager.</summary>
    /// <param name="AClassFilter">Filters by class name. An empty string means all.</param>
    class function Devices(const AClassFilter: string = ''): TArray<TDeviceInfo>; static;

    /// <summary>Connected USB hubs and devices. Each hub is followed by what is plugged into it, and the depth is
/// <c>Level</c>.</summary>
    /// <remarks><c>System.DeviceMonitor</c> reports plugging and unplugging. Raises an exception (<c>EOSError</c>)
    /// if it cannot read.</remarks>
    class function UsbDevices: TArray<TUsbDevice>; static;

    /// <summary>Speakers and microphones. Ones turned off and empty jacks appear too.</summary>
    /// <remarks>Choosing the device to record from is <c>TAudio.Microphones</c> (<c>System.Audio</c>). Raises an
    /// exception (<c>EOSError</c>) if it cannot read.</remarks>
    class function AudioDevices: TArray<TAudioEndpoint>; static;

    /// <summary>Installed programs.</summary>
    /// <remarks>
    ///   Warning: WMI's <c>Win32_Product</c> is not used: querying it alone runs a consistency check on every
    ///   installed MSI, which is slow, and may even repair packages.
    ///   Here the registry <c>Uninstall</c> keys are read (HKLM 64/32-bit + HKCU).
    /// </remarks>
    class function InstalledPrograms: TArray<TInstalledProgram>; static;

    /// <summary>Power and battery state.</summary>
    class function Power: TPowerInfo; static;

    /// <summary>User, session, locale.</summary>
    class function Session: TSessionInfo; static;

    /// <summary>Current load. CPU usage is measured as the difference from the previous call.</summary>
    /// <remarks>Warning: the first call only sets the baseline, and <c>CpuUsagePercent</c> is 0.</remarks>
    class function Performance: TPerformanceInfo; static;

    /// <summary>Everything at once as JSON text. Used as material to attach to a support request.</summary>
    /// <param name="AParts">What to include. Devices and installed programs are the largest and slowest.</param>
    /// <param name="APersonal">Also include things that can identify the person or PC.</param>
    /// <remarks>
    ///   <para>Left out by default: serial numbers and UUIDs, user, PC and domain names, the registered owner, IP and
    ///   MAC addresses, names given to printers, volumes and network connections, names given to devices, Bluetooth
    ///   addresses, and program installation folders. The names of the omitted items are listed in <c>omitted</c>.</para>
    ///   <para>Warning: items are removed by a fixed list of names, so what the remaining text (names of installed
    ///   programs and so on) contains is not known. It is better to show it to the user before sending.</para>
    /// </remarks>
    class function ToJson(AParts: TSysInfoParts = [Low(TSysInfoPart)..High(TSysInfoPart)]; APersonal: Boolean = False): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.DateUtils,
  System.Json,
  System.Generics.Collections,
  Winapi.IpTypes,
  Winapi.IpHlpApi,
  Winapi.WinSpool,
  Win32.NetworkManagement.Ndis,
  System.SysInfo.Hardware,
  System.Win.RegistryExt;
{$ENDREGION}

var
  { SMBIOS 첫 읽기를 한 번만 하게 하는 잠금. }
  GSmbiosLock: TObject;

const
  SMBIOS_PROVIDER = $52534D42;   // 'RSMB'

  // 주의: RTL 의 Winapi.Windows 에 없어 지역 선언한다.
  ENUM_CURRENT_SETTINGS_ = DWORD(-1);
  AF_UNSPEC_ = 0;
  IF_TYPE_SOFTWARE_LOOPBACK_ = 24;

  REL_PROCESSOR_CORE = 0;
  REL_NUMA_NODE = 1;
  REL_CACHE = 2;
  REL_PROCESSOR_PACKAGE = 3;
  REL_ALL = $FFFF;
  ALL_GROUPS = $FFFF;

  IOCTL_STORAGE_QUERY_PROPERTY_ = $002D1400;
  IOCTL_DISK_GET_LENGTH_INFO_ = $0007405C;
  // 주의: <b>용량은 이쪽으로 얻는다.</b> IOCTL_DISK_GET_LENGTH_INFO 는 FILE_READ_ACCESS 를
  //   요구해서 접근 권한 0 으로 연 핸들에서는 실패한다(그래서 크기가 0 으로 남았다).
  //   GET_DRIVE_GEOMETRY_EX 는 FILE_ANY_ACCESS 라 권한 없이도 답한다.
  IOCTL_DISK_GET_DRIVE_GEOMETRY_EX_ = $000700A0;
  // DISK_GEOMETRY_EX 안에서 DiskSize 가 놓인 자리(DISK_GEOMETRY 24바이트 뒤).
  DISK_GEOMETRY_EX_SIZE_OFFSET = 24;

  DIGCF_PRESENT_ = $00000002;
  DIGCF_ALLCLASSES_ = $00000004;
  SPDRP_DEVICEDESC_ = $00000000;
  SPDRP_HARDWAREID_ = $00000001;
  SPDRP_CLASS_ = $00000007;
  SPDRP_MFG_ = $0000000B;
  SPDRP_FRIENDLYNAME_ = $0000000C;

  // 주의: Winapi.IpTypes 에 없어 지역 선언한다.
  GAA_FLAG_INCLUDE_GATEWAYS_ = $0080;

  // sockaddr 계열
  AF_INET_ = 2;
  AF_INET6_ = 23;

  IID_IDXGIFactory1_: TGUID = '{770AAE78-F26F-4DBA-A829-253C83D1B387}';

type
  TOsVersionInfoExW_ = packed record
    dwOSVersionInfoSize: ULONG;
    dwMajorVersion: ULONG;
    dwMinorVersion: ULONG;
    dwBuildNumber: ULONG;
    dwPlatformId: ULONG;
    szCSDVersion: array[0..127] of WideChar;
    wServicePackMajor: USHORT;
    wServicePackMinor: USHORT;
    wSuiteMask: USHORT;
    wProductType: Byte;
    wReserved: Byte;
  end;

  // 주의: <b>packed 로 두면 안 된다</b> — PERFORMANCE_INFORMATION 은 자연 정렬이라
  //   x64 에서 cb(DWORD) 다음에 4바이트 패딩이 들어간다. packed 로 적으면 구조체가
  //   4바이트 짧아져 API 가 cb 를 보고 <b>조용히 실패</b>한다(전 필드 0).
  TPerformanceInformation_ = record
    cb: DWORD;
    CommitTotal: SIZE_T;
    CommitLimit: SIZE_T;
    CommitPeak: SIZE_T;
    PhysicalTotal: SIZE_T;
    PhysicalAvailable: SIZE_T;
    SystemCache: SIZE_T;
    KernelTotal: SIZE_T;
    KernelPaged: SIZE_T;
    KernelNonpaged: SIZE_T;
    PageSize: SIZE_T;
    HandleCount: DWORD;
    ProcessCount: DWORD;
    ThreadCount: DWORD;
  end;

  TStorageDeviceDescriptor_ = packed record
    Version: DWORD;
    Size: DWORD;
    DeviceType: Byte;
    DeviceTypeModifier: Byte;
    RemovableMedia: ByteBool;
    CommandQueueing: ByteBool;
    VendorIdOffset: DWORD;
    ProductIdOffset: DWORD;
    ProductRevisionOffset: DWORD;
    SerialNumberOffset: DWORD;
    BusType: DWORD;
    RawPropertiesLength: DWORD;
    RawDeviceProperties: array[0..0] of Byte;
  end;
  PStorageDeviceDescriptor_ = ^TStorageDeviceDescriptor_;

  // 주의: STORAGE_PROPERTY_QUERY 는 정렬돼 12바이트다. packed 로 두면 9가 되어 드라이버가
  //   크기 검사에서 거절한다.
  TStoragePropertyQuery_ = record
    PropertyId: DWORD;
    QueryType: DWORD;
    AdditionalParameters: array[0..3] of Byte;
  end;

  TSpDevInfoData_ = packed record
    cbSize: DWORD;
    ClassGuid: TGUID;
    DevInst: DWORD;
    Reserved: UINT_PTR;
  end;

  TDxgiAdapterDesc1_ = record
    Description: array[0..127] of WideChar;
    VendorId: UINT;
    DeviceId: UINT;
    SubSysId: UINT;
    Revision: UINT;
    DedicatedVideoMemory: SIZE_T;
    DedicatedSystemMemory: SIZE_T;
    SharedSystemMemory: SIZE_T;
    AdapterLuid: LUID;
    Flags: UINT;
  end;

  IDXGIObject_ = interface(IUnknown)
    ['{AEC22FB8-76F3-4639-9BE0-28EB43A67A2E}']
    function SetPrivateData(const Name: TGUID; DataSize: UINT; pData: Pointer): HRESULT; stdcall;
    function SetPrivateDataInterface(const Name: TGUID; const pUnknown: IUnknown): HRESULT; stdcall;
    function GetPrivateData(const Name: TGUID; var pDataSize: UINT; pData: Pointer): HRESULT; stdcall;
    function GetParent(const riid: TGUID; out ppParent): HRESULT; stdcall;
  end;

  IDXGIAdapter_ = interface(IDXGIObject_)
    ['{2411E7E1-12AC-4CCF-BD14-9798E8534DC0}']
    function EnumOutputs(Output: UINT; out ppOutput): HRESULT; stdcall;
    function GetDesc(out pDesc): HRESULT; stdcall;
    function CheckInterfaceSupport(const InterfaceName: TGUID; out pUMDVersion: Int64): HRESULT; stdcall;
  end;

  IDXGIAdapter1_ = interface(IDXGIAdapter_)
    ['{29038F61-3839-4626-91FD-086879011A05}']
    function GetDesc1(out pDesc: TDxgiAdapterDesc1_): HRESULT; stdcall;
  end;

  IDXGIFactory_ = interface(IDXGIObject_)
    ['{7B7166EC-21C7-44AE-B21A-C9AE321AE369}']
    function EnumAdapters(Adapter: UINT; out ppAdapter): HRESULT; stdcall;
    function MakeWindowAssociation(WindowHandle: HWND; Flags: UINT): HRESULT; stdcall;
    function GetWindowAssociation(out pWindowHandle: HWND): HRESULT; stdcall;
    function CreateSwapChain(const pDevice: IUnknown; pDesc: Pointer; out ppSwapChain): HRESULT; stdcall;
    function CreateSoftwareAdapter(Module: HMODULE; out ppAdapter): HRESULT; stdcall;
  end;

  IDXGIFactory1_ = interface(IDXGIFactory_)
    ['{770AAE78-F26F-4DBA-A829-253C83D1B387}']
    function EnumAdapters1(Adapter: UINT; out ppAdapter: IDXGIAdapter1_): HRESULT; stdcall;
    function IsCurrent: LongBool; stdcall;
  end;

  TCreateDxgiFactory1 = function(const riid: TGUID; out ppFactory): HRESULT; stdcall;

  TSetupDiGetClassDevsW = function(ClassGuid: PGUID; Enumerator: PWideChar;
    hwndParent: HWND; Flags: DWORD): THandle; stdcall;
  TSetupDiEnumDeviceInfo = function(DeviceInfoSet: THandle; MemberIndex: DWORD;
    var DeviceInfoData: TSpDevInfoData_): BOOL; stdcall;
  TSetupDiGetDeviceRegistryPropertyW = function(DeviceInfoSet: THandle;
    const DeviceInfoData: TSpDevInfoData_; Prop: DWORD; PropertyRegDataType: PDWORD;
    PropertyBuffer: PByte; PropertyBufferSize: DWORD; RequiredSize: PDWORD): BOOL; stdcall;
  TSetupDiDestroyDeviceInfoList = function(DeviceInfoSet: THandle): BOOL; stdcall;

function RtlGetVersion(var AInfo: TOsVersionInfoExW_): LongInt; stdcall;
  external 'ntdll.dll' name 'RtlGetVersion';

function GetSystemFirmwareTable(AProvider, ATableID: DWORD; ABuffer: Pointer;
  ASize: DWORD): DWORD; stdcall; external kernel32 name 'GetSystemFirmwareTable';

function GetPhysicallyInstalledSystemMemory(var ATotalKb: UInt64): BOOL; stdcall;
  external kernel32 name 'GetPhysicallyInstalledSystemMemory';

function GetActiveProcessorCount(AGroup: WORD): DWORD; stdcall;
  external kernel32 name 'GetActiveProcessorCount';

function GetFirmwareType(var AType: DWORD): BOOL; stdcall;
  external kernel32 name 'GetFirmwareType';

function GetLogicalProcessorInformationEx(ARel: DWORD; ABuf: Pointer;
  var ALen: DWORD): BOOL; stdcall; external kernel32 name 'GetLogicalProcessorInformationEx';

function GetPerformanceInfo(var AInfo: TPerformanceInformation_; ASize: DWORD): BOOL; stdcall;
  external 'psapi.dll' name 'GetPerformanceInfo';

// 주의: 프린터 API 는 Winapi.WinSpool 이 이미 선언해 두었다 — 여기서 또 선언하지 않는다.

{ ---------- 작은 도우미 ---------- }

// sockaddr 에서 IP 문자열을 만든다.
// 주의: <b>일부러 getnameinfo 를 쓰지 않는다</b> — 그것은 Winsock 이 초기화돼 있어야 하고
//   (WSAStartup), 이 유닛은 「아무것도 초기화하지 않는다」를 지킨다. 바이트를 직접 읽으면
//   의존이 없다.
function SockAddrToText(const AAddr: Pointer; const ALen: Integer): string;
begin
  Result := '';
  if (AAddr = nil) or (ALen < 8) then
  begin
    Exit;
  end;

  var LFamily := PWord(AAddr)^;

  if LFamily = AF_INET_ then
  begin
    var LB := PByte(PByte(AAddr) + 4);
    Result := Format('%d.%d.%d.%d',
      [PByteArray(LB)^[0], PByteArray(LB)^[1], PByteArray(LB)^[2], PByteArray(LB)^[3]]);
    Exit;
  end;

  if (LFamily = AF_INET6_) and (ALen >= 24) then
  begin
    var LW := PByte(PByte(AAddr) + 8);
    var LParts: TArray<string>;
    for var I := 0 to 7 do
    begin
      var LHi := PByteArray(LW)^[I * 2];
      var LLo := PByteArray(LW)^[I * 2 + 1];
      LParts := LParts + [IntToHex((Word(LHi) shl 8) or LLo, 1).ToLower];
    end;

    Result := string.Join(':', LParts);
  end;
end;

function PtrToStr(const APtr: PWideChar): string;
begin
  if APtr = nil then
  begin
    Exit('');
  end;

  Result := Trim(string(APtr));
end;

function ArrToStr(const ABuf; const AMaxChars: Integer): string;
begin
  Result := Trim(string(PWideChar(@ABuf)));
  if Length(Result) > AMaxChars then
  begin
    SetLength(Result, AMaxChars);
  end;
end;

function AnsiAt(const ABuf: TBytes; const AOffset: Integer): string;
begin
  Result := '';
  if (AOffset <= 0) or (AOffset >= Length(ABuf)) then
  begin
    Exit;
  end;

  var LEnd := AOffset;
  while (LEnd < Length(ABuf)) and (ABuf[LEnd] <> 0) do
  begin
    Inc(LEnd);
  end;

  var LRaw: TBytes;
  SetLength(LRaw, LEnd - AOffset);
  if Length(LRaw) > 0 then
  begin
    Move(ABuf[AOffset], LRaw[0], Length(LRaw));
  end;

  Result := Trim(TEncoding.ANSI.GetString(LRaw));
end;

function BusTypeName(const ACode: DWORD): string;
begin
  case ACode of
    1: Result := 'SCSI';
    2: Result := 'ATAPI';
    3: Result := 'ATA';
    4: Result := '1394';
    5: Result := 'SSA';
    6: Result := 'Fibre';
    7: Result := 'USB';
    8: Result := 'RAID';
    9: Result := 'iSCSI';
    10: Result := 'SAS';
    11: Result := 'SATA';
    12: Result := 'SD';
    13: Result := 'MMC';
    17: Result := 'NVMe';
  else
    Result := Format('기타(%d)', [ACode]);
  end;
end;

function ChassisName(const ACode: Byte): string;
begin
  case ACode and $7F of
    1: Result := 'Other';
    3: Result := 'Desktop';
    4: Result := 'Low Profile Desktop';
    5: Result := 'Pizza Box';
    6: Result := 'Mini Tower';
    7: Result := 'Tower';
    8: Result := 'Portable';
    9: Result := 'Laptop';
    10: Result := 'Notebook';
    11: Result := 'Hand Held';
    13: Result := 'All in One';
    14: Result := 'Sub Notebook';
    17: Result := 'Main Server Chassis';
    23: Result := 'Rack Mount Chassis';
    24: Result := 'Sealed-case PC';
    30: Result := 'Tablet';
    31: Result := 'Convertible';
    32: Result := 'Detachable';
    35: Result := 'Mini PC';
    36: Result := 'Stick PC';
  else
    Result := Format('기타(%d)', [ACode and $7F]);
  end;
end;

function MemoryTypeName(const ACode: Byte): string;
begin
  case ACode of
    $18: Result := 'DDR3';
    $1A: Result := 'DDR4';
    $1E: Result := 'LPDDR3';
    $1F: Result := 'LPDDR4';
    $20: Result := 'Logical non-volatile device';
    $22: Result := 'DDR5';
    $23: Result := 'LPDDR5';
  else
    Result := Format('기타(0x%.2x)', [ACode]);
  end;
end;

function FormFactorName(const ACode: Byte): string;
begin
  case ACode of
    8: Result := 'DIMM';
    9: Result := 'TSOP';
    12: Result := 'SODIMM';
    13: Result := 'SRIMM';
  else
    Result := Format('기타(%d)', [ACode]);
  end;
end;

{$REGION 'enum helpers'}
function TFirmwareTypeHelper.ToString: string;
begin
  case Self of
    sfwBios: Result := 'Legacy BIOS';
    sfwUefi: Result := 'UEFI';
  else
    Result := '알 수 없음';
  end;
end;

function TCpuArchHelper.ToString: string;
begin
  case Self of
    scaX86: Result := 'x86';
    scaX64: Result := 'x64';
    scaArm: Result := 'ARM';
    scaArm64: Result := 'ARM64';
  else
    Result := '알 수 없음';
  end;
end;

function TDriveKindHelper.ToString: string;
begin
  case Self of
    sdkNoRoot: Result := '루트 없음';
    sdkRemovable: Result := '이동식';
    sdkFixed: Result := '고정';
    sdkRemote: Result := '네트워크';
    sdkCdRom: Result := 'CD-ROM';
    sdkRamDisk: Result := 'RAM 디스크';
  else
    Result := '알 수 없음';
  end;
end;
{$ENDREGION}

{$REGION 'TOsInfo'}
function TOsInfo.IsWindows11: Boolean;
begin
  Result := (MajorVersion > 10) or ((MajorVersion = 10) and (BuildNumber >= 22000));
end;

function TOsInfo.VersionText: string;
begin
  Result := Format('%d.%d.%d.%d',
    [MajorVersion, MinorVersion, BuildNumber, UpdateBuildRevision]);
end;
{$ENDREGION}

{$REGION 'TMonitorDetails'}
function TMonitorDetails.DiagonalInch: Double;
begin
  if (WidthMm = 0) or (HeightMm = 0) then
  begin
    Exit(0);
  end;

  Result := Sqrt(Sqr(Double(WidthMm)) + Sqr(Double(HeightMm))) / 25.4;
end;
{$ENDREGION}

{$REGION 'TSysInfo — SMBIOS 바탕'}
class function TSysInfo.EnsureSmbios: Boolean;
begin
  if FSmbiosRead then
  begin
    Exit(Length(FSmbiosRaw) > 0);
  end;

  { 주의: 첫 읽기는 한 스레드만 — 「읽었다」 표시를 채우기 전에 세워, 동시에 부른 쪽이 빈 정보를 받았다. 채운 뒤에 세운다. }
  TMonitor.Enter(GSmbiosLock);
  try
    if FSmbiosRead then
    begin
      Exit(Length(FSmbiosRaw) > 0);
    end;

    Result := ReadSmbiosLocked;
    FSmbiosRead := True;
  finally
    TMonitor.Exit(GSmbiosLock);
  end;
end;

class function TSysInfo.ReadSmbiosLocked: Boolean;
begin

  var LSize := GetSystemFirmwareTable(SMBIOS_PROVIDER, 0, nil, 0);
  if LSize = 0 then
  begin
    Exit(False);
  end;

  SetLength(FSmbiosRaw, LSize);
  if GetSystemFirmwareTable(SMBIOS_PROVIDER, 0, @FSmbiosRaw[0], LSize) = 0 then
  begin
    FSmbiosRaw := nil;
    Exit(False);
  end;

  if Length(FSmbiosRaw) >= 3 then
  begin
    FSmbiosVersion := Format('%d.%d', [FSmbiosRaw[1], FSmbiosRaw[2]]);
  end;

  Result := True;
end;

class function TSysInfo.SmbiosString(const AStringsAt: Integer; const AIndex: Byte): string;
begin
  Result := '';
  if AIndex = 0 then
  begin
    Exit;
  end;

  var LPos := AStringsAt;
  var LNth: Byte := 1;
  while (LPos < Length(FSmbiosRaw)) and (FSmbiosRaw[LPos] <> 0) do
  begin
    if LNth = AIndex then
    begin
      Exit(AnsiAt(FSmbiosRaw, LPos));
    end;

    while (LPos < Length(FSmbiosRaw)) and (FSmbiosRaw[LPos] <> 0) do
    begin
      Inc(LPos);
    end;

    Inc(LNth);
    Inc(LPos);
  end;
end;

// 구조체마다 (타입, 고정영역 시작, 고정영역 길이) 를 준다.
class procedure TSysInfo.WalkSmbios(const AProc: TProc<Byte, Integer, Byte>);
begin
  if not EnsureSmbios then
  begin
    Exit;
  end;

  var LLen: DWORD := 0;
  Move(FSmbiosRaw[4], LLen, SizeOf(DWORD));
  var LEnd := 8 + Integer(LLen);
  if LEnd > Length(FSmbiosRaw) then
  begin
    LEnd := Length(FSmbiosRaw);
  end;

  var LPos := 8;
  while LPos + 4 <= LEnd do
  begin
    var LType := FSmbiosRaw[LPos];
    var LHdrLen := FSmbiosRaw[LPos + 1];
    if LHdrLen < 4 then
    begin
      Break;
    end;

    AProc(LType, LPos, LHdrLen);

    // 문자열 표는 NUL NUL 로 끝난다.
    var LScan := LPos + LHdrLen;
    while (LScan + 1 < LEnd) and not ((FSmbiosRaw[LScan] = 0) and (FSmbiosRaw[LScan + 1] = 0)) do
    begin
      Inc(LScan);
    end;

    LPos := LScan + 2;
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — OS'}
class function TSysInfo.OS: TOsInfo;
var
  LVer: TOsVersionInfoExW_;
begin
  Result := Default(TOsInfo);

  FillChar(LVer, SizeOf(LVer), 0);
  LVer.dwOSVersionInfoSize := SizeOf(LVer);
  if RtlGetVersion(LVer) = 0 then
  begin
    Result.MajorVersion := LVer.dwMajorVersion;
    Result.MinorVersion := LVer.dwMinorVersion;
    Result.BuildNumber := LVer.dwBuildNumber;
    Result.IsServer := LVer.wProductType <> 1;
  end;

  { 주의: 프로세스가 아니라 OS 의 비트 수다 — 포인터 크기로 보면 64비트 Windows 의 32비트 빌드가 32비트 OS 로 나왔다. }
  var LNative: TSystemInfo;
  GetNativeSystemInfo(LNative);
  Result.Is64Bit := LNative.wProcessorArchitecture in [PROCESSOR_ARCHITECTURE_AMD64, PROCESSOR_ARCHITECTURE_IA64, 12];
  Result.UptimeMs := GetTickCount64;

  var LReg := TRegistryExt.Create;
  try
    LReg.RootKey := HKEY_LOCAL_MACHINE;
    if LReg.OpenRead('SOFTWARE\Microsoft\Windows NT\CurrentVersion') then
    begin
      Result.ProductName := LReg.ReadString('ProductName');
      Result.DisplayVersion := LReg.ReadString('DisplayVersion');
      Result.EditionId := LReg.ReadString('EditionID');
      Result.RegisteredOrganization := LReg.ReadString('RegisteredOrganization');
      Result.RegisteredOwner := LReg.ReadString('RegisteredOwner');
      Result.UpdateBuildRevision := LReg.ReadInteger('UBR', 0);

      var LSecs := LReg.ReadInt64('InstallDate', 0);
      if LSecs > 0 then
      begin
        Result.InstallDate := UnixToDateTime(LSecs, False);
      end;
    end;
  finally
    LReg.Free;
  end;

  var LFw: DWORD := 0;
  if GetFirmwareType(LFw) then
  begin
    case LFw of
      1: Result.Firmware := sfwBios;
      2: Result.Firmware := sfwUefi;
    end;
  end;

  LReg := TRegistryExt.Create;
  try
    LReg.RootKey := HKEY_LOCAL_MACHINE;
    if LReg.OpenRead('SYSTEM\CurrentControlSet\Control\SecureBoot\State') then
    begin
      Result.SecureBoot := LReg.ReadInteger('UEFISecureBootEnabled', 0) = 1;
    end;
  finally
    LReg.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Machine'}
class function TSysInfo.Machine: TMachineInfo;
begin
  Result := Default(TMachineInfo);
  if not EnsureSmbios then
  begin
    Exit;
  end;

  var LInfo := Default(TMachineInfo);
  WalkSmbios(
    procedure(AType: Byte; APos: Integer; ALen: Byte)
    begin
      var LAt := APos + ALen;
      case AType of
        0:
          begin
            LInfo.BiosVendor := SmbiosString(LAt, FSmbiosRaw[APos + 4]);
            LInfo.BiosVersion := SmbiosString(LAt, FSmbiosRaw[APos + 5]);
            if ALen > 8 then
            begin
              LInfo.BiosDate := SmbiosString(LAt, FSmbiosRaw[APos + 8]);
            end;
          end;

        1:
          begin
            LInfo.Manufacturer := SmbiosString(LAt, FSmbiosRaw[APos + 4]);
            LInfo.Model := SmbiosString(LAt, FSmbiosRaw[APos + 5]);
            LInfo.Version := SmbiosString(LAt, FSmbiosRaw[APos + 6]);
            LInfo.SerialNumber := SmbiosString(LAt, FSmbiosRaw[APos + 7]);
            if ALen >= 25 then
            begin
              var LGuid: TGUID;
              Move(FSmbiosRaw[APos + 8], LGuid, 16);
              LInfo.Uuid := GUIDToString(LGuid);
            end;

            if ALen >= 27 then
            begin
              LInfo.Sku := SmbiosString(LAt, FSmbiosRaw[APos + 25]);
              LInfo.Family := SmbiosString(LAt, FSmbiosRaw[APos + 26]);
            end;
          end;

        2:
          begin
            LInfo.BoardManufacturer := SmbiosString(LAt, FSmbiosRaw[APos + 4]);
            LInfo.BoardProduct := SmbiosString(LAt, FSmbiosRaw[APos + 5]);
            if ALen > 7 then
            begin
              LInfo.BoardSerial := SmbiosString(LAt, FSmbiosRaw[APos + 7]);
            end;
          end;

        3:
          if ALen > 5 then
          begin
            LInfo.ChassisType := ChassisName(FSmbiosRaw[APos + 5]);
          end;
      end;
    end);

  LInfo.SmbiosVersion := FSmbiosVersion;
  Result := LInfo;
end;
{$ENDREGION}

{$REGION 'TSysInfo — CPU'}
class function TSysInfo.Cpu: TCpuInfo;
var
  LSi: TSystemInfo;
begin
  Result := Default(TCpuInfo);

  var LReg := TRegistryExt.Create;
  try
    LReg.RootKey := HKEY_LOCAL_MACHINE;
    if LReg.OpenRead('HARDWARE\DESCRIPTION\System\CentralProcessor\0') then
    begin
      Result.Name := LReg.ReadString('ProcessorNameString');
      Result.Vendor := LReg.ReadString('VendorIdentifier');
      Result.Identifier := LReg.ReadString('Identifier');
      Result.MHz := LReg.ReadInteger('~MHz', 0);
    end;
  finally
    LReg.Free;
  end;

  GetNativeSystemInfo(LSi);
  case LSi.wProcessorArchitecture of
    0: Result.Arch := scaX86;
    5: Result.Arch := scaArm;
    9: Result.Arch := scaX64;
    12: Result.Arch := scaArm64;
  end;

  Result.PageSize := LSi.dwPageSize;
  Result.LogicalCount := GetActiveProcessorCount(ALL_GROUPS);

  var LLen: DWORD := 0;
  GetLogicalProcessorInformationEx(REL_ALL, nil, LLen);
  if LLen = 0 then
  begin
    Exit;
  end;

  var LBuf: TBytes;
  SetLength(LBuf, LLen);
  if not GetLogicalProcessorInformationEx(REL_ALL, @LBuf[0], LLen) then
  begin
    Exit;
  end;

  var LOff := 0;
  while LOff + 8 <= Integer(LLen) do
  begin
    var LRel: DWORD := 0;
    var LSz: DWORD := 0;
    Move(LBuf[LOff], LRel, 4);
    Move(LBuf[LOff + 4], LSz, 4);
    if LSz = 0 then
    begin
      Break;
    end;

    case LRel of
      REL_PROCESSOR_CORE: Inc(Result.PhysicalCores);
      REL_PROCESSOR_PACKAGE: Inc(Result.Sockets);
      REL_NUMA_NODE: Inc(Result.NumaNodes);
      REL_CACHE:
        if LOff + 16 <= Integer(LLen) then
        begin
          var LLevel := LBuf[LOff + 8];
          var LCacheSz: DWORD := 0;
          Move(LBuf[LOff + 12], LCacheSz, 4);
          case LLevel of
            1: Inc(Result.L1CacheKb, LCacheSz div 1024);
            2: Inc(Result.L2CacheKb, LCacheSz div 1024);
            3: Inc(Result.L3CacheKb, LCacheSz div 1024);
          end;
        end;
    end;

    Inc(LOff, LSz);
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Memory'}
class function TSysInfo.Memory: TMemoryInfo;
var
  LMs: TMemoryStatusEx;
begin
  Result := Default(TMemoryInfo);

  FillChar(LMs, SizeOf(LMs), 0);
  LMs.dwLength := SizeOf(LMs);
  if GlobalMemoryStatusEx(LMs) then
  begin
    Result.TotalPhysical := LMs.ullTotalPhys;
    Result.AvailPhysical := LMs.ullAvailPhys;
    Result.TotalVirtual := LMs.ullTotalVirtual;
    Result.AvailVirtual := LMs.ullAvailVirtual;
    Result.TotalPageFile := LMs.ullTotalPageFile;
    Result.AvailPageFile := LMs.ullAvailPageFile;
    Result.LoadPercent := LMs.dwMemoryLoad;
  end;

  var LKb: UInt64 := 0;
  if GetPhysicallyInstalledSystemMemory(LKb) then
  begin
    Result.InstalledPhysical := LKb * 1024;
  end;

  var LList := TList<TMemoryModule>.Create;
  try
    WalkSmbios(
      procedure(AType: Byte; APos: Integer; ALen: Byte)
      begin
        if (AType <> 17) or (ALen < 21) then
        begin
          Exit;
        end;

        var LRawSize: Word := 0;
        Move(FSmbiosRaw[APos + 12], LRawSize, 2);
        if (LRawSize = 0) or (LRawSize = $FFFF) then
        begin
          Exit;   // 비어 있는 슬롯
        end;

        { 주의: SMBIOS 의 특수값을 푼다 — $7FFF 면 실제 크기가 확장 크기(오프셋 $1C, MB 단위 DWORD)에 있고, 15번 비트가
          켜져 있으면 KB 단위다. 그대로 쓰면 32·64GB 모듈이 모두 32767MB 로 보였다. }
        var LSizeMb: Cardinal := LRawSize;
        if (LRawSize = $7FFF) and (ALen >= $20) then
        begin
          Move(FSmbiosRaw[APos + $1C], LSizeMb, 4);
        end
        else
        if (LRawSize and $8000) <> 0 then
        begin
          LSizeMb := (LRawSize and $7FFF) div 1024;
        end;

        var LAt := APos + ALen;
        var LMod := Default(TMemoryModule);
        LMod.SizeMb := LSizeMb;
        LMod.FormFactor := FormFactorName(FSmbiosRaw[APos + 14]);
        LMod.BankLocator := SmbiosString(LAt, FSmbiosRaw[APos + 17]);
        LMod.Locator := SmbiosString(LAt, FSmbiosRaw[APos + 16]);
        LMod.MemoryType := MemoryTypeName(FSmbiosRaw[APos + 18]);

        if ALen >= 23 then
        begin
          var LSpeed: Word := 0;
          Move(FSmbiosRaw[APos + 21], LSpeed, 2);
          LMod.SpeedMts := LSpeed;
        end;

        if ALen >= 24 then
        begin
          LMod.Manufacturer := SmbiosString(LAt, FSmbiosRaw[APos + 23]);
        end;

        if ALen >= 25 then
        begin
          LMod.SerialNumber := SmbiosString(LAt, FSmbiosRaw[APos + 24]);
        end;

        if ALen >= 27 then
        begin
          LMod.PartNumber := SmbiosString(LAt, FSmbiosRaw[APos + 26]);
        end;

        LList.Add(LMod);
      end);

    Result.Modules := LList.ToArray;
  finally
    LList.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Displays / GPU / Monitors'}
class function TSysInfo.Displays: TArray<TDisplayInfo>;
var
  LDev: TDisplayDevice;
  LMode: TDeviceMode;
begin
  Result := nil;

  var LIdx: DWORD := 0;
  while True do
  begin
    FillChar(LDev, SizeOf(LDev), 0);
    LDev.cb := SizeOf(LDev);
    if not EnumDisplayDevices(nil, LIdx, LDev, 0) then
    begin
      Break;
    end;

    Inc(LIdx);

    if (LDev.StateFlags and DISPLAY_DEVICE_ATTACHED_TO_DESKTOP) = 0 then
    begin
      Continue;
    end;

    var LItem := Default(TDisplayInfo);
    LItem.DeviceName := ArrToStr(LDev.DeviceName, 32);
    LItem.AdapterName := ArrToStr(LDev.DeviceString, 128);
    LItem.IsPrimary := (LDev.StateFlags and DISPLAY_DEVICE_PRIMARY_DEVICE) <> 0;

    FillChar(LMode, SizeOf(LMode), 0);
    LMode.dmSize := SizeOf(LMode);
    if EnumDisplaySettings(LDev.DeviceName, ENUM_CURRENT_SETTINGS_, LMode) then
    begin
      LItem.Width := LMode.dmPelsWidth;
      LItem.Height := LMode.dmPelsHeight;
      LItem.RefreshHz := LMode.dmDisplayFrequency;
      LItem.BitsPerPixel := LMode.dmBitsPerPel;
    end;

    Result := Result + [LItem];
  end;
end;

class function TSysInfo.Gpus: TArray<TGpuInfo>;
var
  // 주의: 인라인 변수에 프로시저 타입 캐스트(`T(GetProcAddress(...))`)를 쓰면 컴파일러가
  //   그것을 <b>호출</b>로 읽어 E2035 가 난다. var 블록 + `@X :=` 관용구로 적는다.
  LCreate: TCreateDxgiFactory1;
begin
  Result := nil;

  var LLib := LoadLibrary('dxgi.dll');
  if LLib = 0 then
  begin
    Exit;
  end;

  try
    @LCreate := GetProcAddress(LLib, 'CreateDXGIFactory1');
    if not Assigned(LCreate) then
    begin
      Exit;
    end;

    var LFactory: IDXGIFactory1_ := nil;
    if LCreate(IID_IDXGIFactory1_, LFactory) <> S_OK then
    begin
      Exit;
    end;

    var LIdx: UINT := 0;
    while True do
    begin
      var LAdapter: IDXGIAdapter1_ := nil;
      if LFactory.EnumAdapters1(LIdx, LAdapter) <> S_OK then
      begin
        Break;
      end;

      Inc(LIdx);

      var LDesc := Default(TDxgiAdapterDesc1_);
      if LAdapter.GetDesc1(LDesc) = S_OK then
      begin
        var LItem := Default(TGpuInfo);
        LItem.Description := ArrToStr(LDesc.Description, 128);
        LItem.VendorId := LDesc.VendorId;
        LItem.DeviceId := LDesc.DeviceId;
        LItem.DedicatedVideoMemory := LDesc.DedicatedVideoMemory;
        LItem.DedicatedSystemMemory := LDesc.DedicatedSystemMemory;
        LItem.SharedSystemMemory := LDesc.SharedSystemMemory;
        LItem.IsSoftware := (LDesc.Flags and 2) <> 0;
        Result := Result + [LItem];
      end;

      LAdapter := nil;
    end;

    LFactory := nil;
  finally
    FreeLibrary(LLib);
  end;
end;

// EDID 앞 128바이트만 본다 — 제조사·제품·시리얼·크기·연도가 거기 있다.
function ParseEdid(const AData: TBytes; var AInfo: TMonitorDetails): Boolean;
begin
  Result := False;
  if Length(AData) < 128 then
  begin
    Exit;
  end;

  // 고정 헤더 00 FF FF FF FF FF FF 00
  if (AData[0] <> 0) or (AData[1] <> $FF) or (AData[7] <> 0) then
  begin
    Exit;
  end;

  // 제조사 코드는 5비트씩 눌러 담은 세 글자다.
  var LId := (Word(AData[8]) shl 8) or AData[9];
  AInfo.ManufacturerCode :=
    Char(Ord('A') + ((LId shr 10) and $1F) - 1) +
    Char(Ord('A') + ((LId shr 5) and $1F) - 1) +
    Char(Ord('A') + (LId and $1F) - 1);

  AInfo.ProductCode := IntToHex((Word(AData[11]) shl 8) or AData[10], 4);
  AInfo.ManufactureYear := 1990 + AData[17];
  AInfo.WidthMm := AData[21] * 10;
  AInfo.HeightMm := AData[22] * 10;

  // 서술자 4개(54,72,90,108)에서 이름(FC)과 시리얼(FF)을 찾는다.
  for var I := 0 to 3 do
  begin
    var LAt := 54 + I * 18;
    if LAt + 18 > Length(AData) then
    begin
      Break;
    end;

    if (AData[LAt] <> 0) or (AData[LAt + 1] <> 0) then
    begin
      Continue;   // 타이밍 서술자
    end;

    var LText := '';
    for var J := 5 to 17 do
    begin
      var LCh := AData[LAt + J];
      if (LCh = $0A) or (LCh = 0) then
      begin
        Break;
      end;

      LText := LText + Char(LCh);
    end;

    LText := Trim(LText);
    case AData[LAt + 3] of
      $FC: AInfo.Name := LText;
      $FF: AInfo.SerialNumber := LText;
    end;
  end;

  Result := True;
end;

class function TSysInfo.Monitors: TArray<TMonitorDetails>;
begin
  Result := nil;

  var LReg := TRegistryExt.Create;
  try
    LReg.RootKey := HKEY_LOCAL_MACHINE;
    if not LReg.OpenRead('SYSTEM\CurrentControlSet\Enum\DISPLAY') then
    begin
      Exit;
    end;

    var LVendors := LReg.GetKeyNames;
    for var LVendor in LVendors do
    begin
      var LV := TRegistryExt.Create;
      try
        LV.RootKey := HKEY_LOCAL_MACHINE;
        if not LV.OpenRead('SYSTEM\CurrentControlSet\Enum\DISPLAY\' + LVendor) then
        begin
          Continue;
        end;

        for var LInst in LV.GetKeyNames do
        begin
          var LD := TRegistryExt.Create;
          try
            LD.RootKey := HKEY_LOCAL_MACHINE;
            if not LD.OpenRead(Format('SYSTEM\CurrentControlSet\Enum\DISPLAY\%s\%s\Device Parameters',
              [LVendor, LInst])) then
            begin
              Continue;
            end;

            var LEdid := LD.ReadBinary('EDID');
            var LItem := Default(TMonitorDetails);
            LItem.DeviceId := LVendor + '\' + LInst;
            if ParseEdid(LEdid, LItem) then
            begin
              Result := Result + [LItem];
            end;
          finally
            LD.Free;
          end;
        end;
      finally
        LV.Free;
      end;
    end;
  finally
    LReg.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Drives / Storage'}
class function TSysInfo.Drives: TArray<TDriveInfo>;
var
  LVolName: array[0..MAX_PATH] of Char;
  LFsName: array[0..MAX_PATH] of Char;
  LSerial: DWORD;
  LMaxLen: DWORD;
  LFlags: DWORD;
  LFree: UInt64;
  LTotal: UInt64;
  LTotalFree: UInt64;
begin
  Result := nil;

  var LBits := GetLogicalDrives;
  for var I := 0 to 25 do
  begin
    if (LBits and (1 shl I)) = 0 then
    begin
      Continue;
    end;

    var LLetter := Char(Ord('A') + I);
    var LRoot: string := Concat(LLetter, ':\');
    var LItem := Default(TDriveInfo);
    LItem.Root := LRoot;

    case GetDriveType(PChar(LRoot)) of
      1: LItem.Kind := sdkNoRoot;
      2: LItem.Kind := sdkRemovable;
      3: LItem.Kind := sdkFixed;
      4: LItem.Kind := sdkRemote;
      5: LItem.Kind := sdkCdRom;
      6: LItem.Kind := sdkRamDisk;
    end;

    FillChar(LVolName, SizeOf(LVolName), 0);
    FillChar(LFsName, SizeOf(LFsName), 0);
    LSerial := 0;
    if GetVolumeInformation(PChar(LRoot), LVolName, MAX_PATH, LSerial, LMaxLen,
      LFlags, LFsName, MAX_PATH) then
    begin
      LItem.VolumeName := ArrToStr(LVolName, MAX_PATH);
      LItem.FileSystem := ArrToStr(LFsName, MAX_PATH);
      LItem.SerialNumber := LSerial;
      LItem.IsReady := True;
    end;

    if GetDiskFreeSpaceEx(PChar(LRoot), LFree, LTotal, LTotalFree) then
    begin
      LItem.FreeBytes := LFree;
      LItem.TotalBytes := LTotal;
      LItem.IsReady := True;
    end;

    Result := Result + [LItem];
  end;
end;

class function TSysInfo.StorageDevices: TArray<TStorageDeviceInfo>;
var
  LQuery: TStoragePropertyQuery_;
  LBuf: array[0..1023] of Byte;
  LRet: DWORD;
  LLength: Int64;
begin
  Result := nil;

  for var I := 0 to 31 do
  begin
    var LPath := Format('\\.\PhysicalDrive%d', [I]);

    // 주의: 접근 권한 0 으로 연다 — 그래야 관리자가 아니어도 속성 조회가 된다.
    var LHandle := CreateFile(PChar(LPath), 0,
      FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
    if LHandle = INVALID_HANDLE_VALUE then
    begin
      Continue;
    end;

    try
      FillChar(LQuery, SizeOf(LQuery), 0);
      LQuery.PropertyId := 0;   // StorageDeviceProperty
      LQuery.QueryType := 0;    // PropertyStandardQuery
      FillChar(LBuf, SizeOf(LBuf), 0);
      LRet := 0;

      if not DeviceIoControl(LHandle, IOCTL_STORAGE_QUERY_PROPERTY_, @LQuery,
        SizeOf(LQuery), @LBuf, SizeOf(LBuf), LRet, nil) then
      begin
        Continue;
      end;

      var LDesc := PStorageDeviceDescriptor_(@LBuf[0]);
      var LRaw: TBytes;
      SetLength(LRaw, SizeOf(LBuf));
      Move(LBuf[0], LRaw[0], SizeOf(LBuf));

      var LItem := Default(TStorageDeviceInfo);
      LItem.Index := I;
      LItem.VendorId := AnsiAt(LRaw, LDesc.VendorIdOffset);
      LItem.ProductId := AnsiAt(LRaw, LDesc.ProductIdOffset);
      LItem.ProductRevision := AnsiAt(LRaw, LDesc.ProductRevisionOffset);
      LItem.SerialNumber := AnsiAt(LRaw, LDesc.SerialNumberOffset);
      LItem.BusType := BusTypeName(LDesc.BusType);
      LItem.IsRemovable := LDesc.RemovableMedia;

      var LGeom: array[0..127] of Byte;
      FillChar(LGeom, SizeOf(LGeom), 0);
      if DeviceIoControl(LHandle, IOCTL_DISK_GET_DRIVE_GEOMETRY_EX_, nil, 0,
        @LGeom, SizeOf(LGeom), LRet, nil) and (LRet > DISK_GEOMETRY_EX_SIZE_OFFSET + 8) then
      begin
        Move(LGeom[DISK_GEOMETRY_EX_SIZE_OFFSET], LLength, SizeOf(LLength));
        LItem.SizeBytes := LLength;
      end
      else
      begin
        // 권한이 있으면 이쪽이 더 정확하다(파티션 정렬을 뺀 실제 길이).
        LLength := 0;
        if DeviceIoControl(LHandle, IOCTL_DISK_GET_LENGTH_INFO_, nil, 0,
          @LLength, SizeOf(LLength), LRet, nil) then
        begin
          LItem.SizeBytes := LLength;
        end;
      end;

      Result := Result + [LItem];
    finally
      CloseHandle(LHandle);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Network'}
class function TSysInfo.NetAdapters: TArray<TNetAdapterInfo>;
var
  LLen: ULONG;
  LBuf: TBytes;
begin
  Result := nil;

  LLen := 0;
  if GetAdaptersAddresses(AF_UNSPEC_, GAA_FLAG_INCLUDE_GATEWAYS_, nil, nil, @LLen)
    <> ERROR_BUFFER_OVERFLOW then
  begin
    Exit;
  end;

  SetLength(LBuf, LLen);
  var LFirst := PIP_ADAPTER_ADDRESSES(@LBuf[0]);
  if GetAdaptersAddresses(AF_UNSPEC_, GAA_FLAG_INCLUDE_GATEWAYS_, nil, LFirst, @LLen)
    <> NO_ERROR then
  begin
    Exit;
  end;

  var LCur := LFirst;
  while LCur <> nil do
  begin
    var LItem := Default(TNetAdapterInfo);
    LItem.Name := string(AnsiString(LCur.AdapterName));
    LItem.FriendlyName := PtrToStr(LCur.FriendlyName);
    LItem.Description := PtrToStr(LCur.Description);
    LItem.IfType := LCur.IfType;
    LItem.IsLoopback := LCur.IfType = IF_TYPE_SOFTWARE_LOOPBACK_;
    LItem.IsUp := LCur.OperStatus = IfOperStatusUp;
    LItem.Mtu := LCur.Mtu;
    LItem.TransmitSpeedBps := LCur.TransmitLinkSpeed;
    LItem.ReceiveSpeedBps := LCur.ReceiveLinkSpeed;
    LItem.DnsSuffix := PtrToStr(LCur.DnsSuffix);

    for var I := 0 to Integer(LCur.PhysicalAddressLength) - 1 do
    begin
      if I > 0 then
      begin
        LItem.MacAddress := LItem.MacAddress + '-';
      end;

      LItem.MacAddress := LItem.MacAddress + IntToHex(LCur.PhysicalAddress[I], 2);
    end;

    var LUni := LCur.FirstUnicastAddress;
    while LUni <> nil do
    begin
      var LIp := SockAddrToText(LUni.Address.lpSockaddr, LUni.Address.iSockaddrLength);
      if LIp <> '' then
      begin
        LItem.IpAddresses := LItem.IpAddresses + [LIp];
      end;

      LUni := LUni.Next;
    end;

    var LGw := LCur.FirstGatewayAddress;
    while LGw <> nil do
    begin
      var LIp := SockAddrToText(LGw.Address.lpSockaddr, LGw.Address.iSockaddrLength);
      if LIp <> '' then
      begin
        LItem.Gateways := LItem.Gateways + [LIp];
      end;

      LGw := LGw.Next;
    end;

    var LDns := LCur.FirstDnsServerAddress;
    while LDns <> nil do
    begin
      var LIp := SockAddrToText(LDns.Address.lpSockaddr, LDns.Address.iSockaddrLength);
      if LIp <> '' then
      begin
        LItem.DnsServers := LItem.DnsServers + [LIp];
      end;

      LDns := LDns.Next;
    end;

    Result := Result + [LItem];
    LCur := LCur.Next;
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Printers'}
class function TSysInfo.Printers: TArray<TPrinterInfo>;
var
  LNeeded: DWORD;
  LReturned: DWORD;
  LBuf: TBytes;
  LDefault: array[0..511] of Char;
  LSize: DWORD;
begin
  Result := nil;

  var LDefName := '';
  LSize := Length(LDefault);
  FillChar(LDefault, SizeOf(LDefault), 0);
  if GetDefaultPrinter(@LDefault[0], @LSize) then
  begin
    LDefName := ArrToStr(LDefault, 511);
  end;

  LNeeded := 0;
  LReturned := 0;
  EnumPrinters(PRINTER_ENUM_LOCAL or PRINTER_ENUM_CONNECTIONS, nil, 2, nil, 0,
    LNeeded, LReturned);
  if LNeeded = 0 then
  begin
    Exit;
  end;

  SetLength(LBuf, LNeeded);
  if not EnumPrinters(PRINTER_ENUM_LOCAL or PRINTER_ENUM_CONNECTIONS, nil, 2,
    @LBuf[0], LNeeded, LNeeded, LReturned) then
  begin
    Exit;
  end;

  var LArr := PPrinterInfo2(@LBuf[0]);
  for var I := 0 to Integer(LReturned) - 1 do
  begin
    var LRec := PPrinterInfo2(PByte(LArr) + NativeInt(I) * SizeOf(TPrinterInfo2));
    var LItem := Default(TPrinterInfo);
    LItem.Name := PtrToStr(LRec.pPrinterName);
    LItem.DriverName := PtrToStr(LRec.pDriverName);
    LItem.PortName := PtrToStr(LRec.pPortName);
    LItem.Location := PtrToStr(LRec.pLocation);
    LItem.Comment := PtrToStr(LRec.pComment);
    LItem.JobCount := LRec.cJobs;
    LItem.IsNetwork := (LRec.Attributes and PRINTER_ATTRIBUTE_NETWORK) <> 0;
    LItem.IsShared := (LRec.Attributes and PRINTER_ATTRIBUTE_SHARED) <> 0;
    LItem.IsDefault := SameText(LItem.Name, LDefName);

    if LRec.Status = 0 then
    begin
      LItem.StatusText := '준비';
    end
    else
    begin
      LItem.StatusText := Format('상태 0x%.8x', [LRec.Status]);
    end;

    Result := Result + [LItem];
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Devices'}
class function TSysInfo.Devices(const AClassFilter: string): TArray<TDeviceInfo>;
var
  LData: TSpDevInfoData_;
  LProp: array[0..1023] of Byte;
  LNeeded: DWORD;
  LGetDevs: TSetupDiGetClassDevsW;
  LEnum: TSetupDiEnumDeviceInfo;
  LGetProp: TSetupDiGetDeviceRegistryPropertyW;
  LDestroy: TSetupDiDestroyDeviceInfoList;
begin
  Result := nil;

  var LLib := LoadLibrary('setupapi.dll');
  if LLib = 0 then
  begin
    Exit;
  end;

  try
    @LGetDevs := GetProcAddress(LLib, 'SetupDiGetClassDevsW');
    @LEnum := GetProcAddress(LLib, 'SetupDiEnumDeviceInfo');
    @LGetProp := GetProcAddress(LLib, 'SetupDiGetDeviceRegistryPropertyW');
    @LDestroy := GetProcAddress(LLib, 'SetupDiDestroyDeviceInfoList');
    if not (Assigned(LGetDevs) and Assigned(LEnum) and Assigned(LGetProp) and Assigned(LDestroy)) then
    begin
      Exit;
    end;

    var LSet := LGetDevs(nil, nil, 0, DIGCF_PRESENT_ or DIGCF_ALLCLASSES_);
    if LSet = INVALID_HANDLE_VALUE then
    begin
      Exit;
    end;

    try
      var LIdx: DWORD := 0;
      while True do
      begin
        FillChar(LData, SizeOf(LData), 0);
        LData.cbSize := SizeOf(LData);
        if not LEnum(LSet, LIdx, LData) then
        begin
          Break;
        end;

        Inc(LIdx);

        var LItem := Default(TDeviceInfo);

        FillChar(LProp, SizeOf(LProp), 0);
        if LGetProp(LSet, LData, SPDRP_CLASS_, nil, @LProp[0], SizeOf(LProp), @LNeeded) then
        begin
          LItem.ClassName := string(PWideChar(@LProp[0]));
        end;

        if (AClassFilter <> '') and not SameText(LItem.ClassName, AClassFilter) then
        begin
          Continue;
        end;

        FillChar(LProp, SizeOf(LProp), 0);
        if LGetProp(LSet, LData, SPDRP_DEVICEDESC_, nil, @LProp[0], SizeOf(LProp), @LNeeded) then
        begin
          LItem.Description := string(PWideChar(@LProp[0]));
        end;

        FillChar(LProp, SizeOf(LProp), 0);
        if LGetProp(LSet, LData, SPDRP_FRIENDLYNAME_, nil, @LProp[0], SizeOf(LProp), @LNeeded) then
        begin
          LItem.FriendlyName := string(PWideChar(@LProp[0]));
        end;

        FillChar(LProp, SizeOf(LProp), 0);
        if LGetProp(LSet, LData, SPDRP_MFG_, nil, @LProp[0], SizeOf(LProp), @LNeeded) then
        begin
          LItem.Manufacturer := string(PWideChar(@LProp[0]));
        end;

        FillChar(LProp, SizeOf(LProp), 0);
        if LGetProp(LSet, LData, SPDRP_HARDWAREID_, nil, @LProp[0], SizeOf(LProp), @LNeeded) then
        begin
          LItem.HardwareId := string(PWideChar(@LProp[0]));
        end;

        Result := Result + [LItem];
      end;
    finally
      LDestroy(LSet);
    end;
  finally
    FreeLibrary(LLib);
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — InstalledPrograms'}
class function TSysInfo.InstalledPrograms: TArray<TInstalledProgram>;

  procedure Scan(const ARoot: HKEY; const APath: string; const APerUser: Boolean;
    const AIs32On64: Boolean; const AList: TList<TInstalledProgram>);
  begin
    var LReg := TRegistryExt.Create;
    try
      LReg.RootKey := ARoot;
      if not LReg.OpenRead(APath) then
      begin
        Exit;
      end;

      var LKeys := LReg.GetKeyNames;
      for var LKey in LKeys do
      begin
        var LSub := TRegistryExt.Create;
        try
          LSub.RootKey := ARoot;
          if not LSub.OpenRead(APath + '\' + LKey) then
          begin
            Continue;
          end;

          var LName := LSub.ReadString('DisplayName');
          if LName = '' then
          begin
            Continue;
          end;

          // 시스템 구성 요소·업데이트는 목록에서 뺀다(제어판도 그렇게 한다).
          if LSub.ReadInteger('SystemComponent', 0) = 1 then
          begin
            Continue;
          end;

          if LSub.ReadString('ParentKeyName') <> '' then
          begin
            Continue;
          end;

          var LItem := Default(TInstalledProgram);
          LItem.DisplayName := LName;
          LItem.DisplayVersion := LSub.ReadString('DisplayVersion');
          LItem.Publisher := LSub.ReadString('Publisher');
          LItem.InstallLocation := LSub.ReadString('InstallLocation');
          LItem.UninstallString := LSub.ReadString('UninstallString');
          LItem.EstimatedSizeKb := LSub.ReadInteger('EstimatedSize', 0);
          LItem.InstallDate := LSub.ReadString('InstallDate');
          LItem.IsPerUser := APerUser;
          LItem.Is32BitOn64 := AIs32On64;
          AList.Add(LItem);
        finally
          LSub.Free;
        end;
      end;
    finally
      LReg.Free;
    end;
  end;

const
  UNINSTALL_PATH = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall';
  UNINSTALL_WOW = 'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall';
begin
  var LList := TList<TInstalledProgram>.Create;
  try
    Scan(HKEY_LOCAL_MACHINE, UNINSTALL_PATH, False, False, LList);
    Scan(HKEY_LOCAL_MACHINE, UNINSTALL_WOW, False, True, LList);
    Scan(HKEY_CURRENT_USER, UNINSTALL_PATH, True, False, LList);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TSysInfo — Power / Session / Performance'}
class function TSysInfo.Power: TPowerInfo;
var
  LPs: TSystemPowerStatus;
begin
  Result := Default(TPowerInfo);
  Result.BatteryPercent := -1;
  Result.BatterySecondsLeft := -1;

  if not GetSystemPowerStatus(LPs) then
  begin
    Exit;
  end;

  Result.OnAcPower := LPs.ACLineStatus = 1;
  Result.HasBattery := (LPs.BatteryFlag and 128) = 0;
  Result.IsCharging := (LPs.BatteryFlag and 8) <> 0;

  if LPs.BatteryLifePercent <> 255 then
  begin
    Result.BatteryPercent := LPs.BatteryLifePercent;
  end;

  if LPs.BatteryLifeTime <> DWORD(-1) then
  begin
    Result.BatterySecondsLeft := LPs.BatteryLifeTime;
  end;
end;

class function TSysInfo.Session: TSessionInfo;
var
  LName: array[0..511] of Char;
  LSize: DWORD;
  LTz: TTimeZoneInformation;
  LToken: THandle;
  LElev: TOKEN_ELEVATION;
  LLen: DWORD;
begin
  Result := Default(TSessionInfo);

  LSize := Length(LName);
  FillChar(LName, SizeOf(LName), 0);
  if GetComputerNameEx(ComputerNameDnsHostname, LName, LSize) then
  begin
    Result.ComputerName := ArrToStr(LName, 511);
  end;

  LSize := Length(LName);
  FillChar(LName, SizeOf(LName), 0);
  if GetComputerNameEx(ComputerNameDnsDomain, LName, LSize) then
  begin
    Result.DnsDomain := ArrToStr(LName, 511);
  end;

  LSize := Length(LName);
  FillChar(LName, SizeOf(LName), 0);
  if GetUserName(LName, LSize) then
  begin
    Result.UserName := ArrToStr(LName, 511);
  end;

  Result.UserDomain := GetEnvironmentVariable('USERDOMAIN');

  FillChar(LName, SizeOf(LName), 0);
  if GetUserDefaultLocaleName(LName, Length(LName)) > 0 then
  begin
    Result.LocaleName := ArrToStr(LName, 511);
  end;

  if GetTimeZoneInformation(LTz) <> TIME_ZONE_ID_INVALID then
  begin
    Result.TimeZoneName := ArrToStr(LTz.StandardName, 32);
    Result.TimeZoneBiasMinutes := LTz.Bias;
  end;

  ProcessIdToSessionId(GetCurrentProcessId, Result.SessionId);
  Result.IsRemoteSession := GetSystemMetrics(SM_REMOTESESSION) <> 0;

  if OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, LToken) then
  begin
    try
      LLen := 0;
      if GetTokenInformation(LToken, TokenElevation, @LElev, SizeOf(LElev), LLen) then
      begin
        Result.IsElevated := LElev.TokenIsElevated <> 0;
      end;
    finally
      CloseHandle(LToken);
    end;
  end;
end;

class function TSysInfo.Performance: TPerformanceInfo;
var
  LIdle: TFileTime;
  LKernel: TFileTime;
  LUser: TFileTime;
  LPi: TPerformanceInformation_;
begin
  Result := Default(TPerformanceInfo);

  FillChar(LPi, SizeOf(LPi), 0);
  LPi.cb := SizeOf(LPi);
  if GetPerformanceInfo(LPi, SizeOf(LPi)) then
  begin
    Result.ProcessCount := LPi.ProcessCount;
    Result.ThreadCount := LPi.ThreadCount;
    Result.HandleCount := LPi.HandleCount;
    Result.CommitTotalBytes := UInt64(LPi.CommitTotal) * LPi.PageSize;
    Result.CommitLimitBytes := UInt64(LPi.CommitLimit) * LPi.PageSize;
    Result.KernelPagedBytes := UInt64(LPi.KernelPaged) * LPi.PageSize;
    Result.KernelNonPagedBytes := UInt64(LPi.KernelNonpaged) * LPi.PageSize;
  end;

  if not GetSystemTimes(@LIdle, @LKernel, @LUser) then
  begin
    Exit;
  end;

  var LNowIdle := (UInt64(LIdle.dwHighDateTime) shl 32) or LIdle.dwLowDateTime;
  var LNowKernel := (UInt64(LKernel.dwHighDateTime) shl 32) or LKernel.dwLowDateTime;
  var LNowUser := (UInt64(LUser.dwHighDateTime) shl 32) or LUser.dwLowDateTime;

  if (FLastKernel <> 0) or (FLastUser <> 0) then
  begin
    var LDiffIdle := LNowIdle - FLastIdle;
    var LDiffTotal := (LNowKernel - FLastKernel) + (LNowUser - FLastUser);
    if LDiffTotal > 0 then
    begin
      Result.CpuUsagePercent := (1 - (LDiffIdle / LDiffTotal)) * 100;
      if Result.CpuUsagePercent < 0 then
      begin
        Result.CpuUsagePercent := 0;
      end;
    end;
  end;

  FLastIdle := LNowIdle;
  FLastKernel := LNowKernel;
  FLastUser := LNowUser;
end;
{$ENDREGION}

{$REGION 'TSysInfo — JSON'}
type
  { 지금 있는 정보를 JSON 으로 옮긴다. 새 필드가 저절로 섞이지 않게 하나씩 적는다. }
  TSysInfoWriter = class
  strict private
    FOmitted: TStringList;
    FPersonal: Boolean;
    FRoot: TJsonObject;
    procedure Personal(ATarget: TJsonObject; const APath, AName, AValue: string); overload;
    procedure Personal(ATarget: TJsonObject; const APath, AName: string; const AValues: TArray<string>); overload;
    procedure WriteCpu;
    procedure WriteDevices;
    procedure WriteDisplay;
    procedure WriteMachine;
    procedure WriteMemory;
    procedure WriteNetwork;
    procedure WriteOS;
    procedure WritePerformance;
    procedure WritePower;
    procedure WritePrinters;
    procedure WritePrograms;
    procedure WriteSession;
    procedure WriteStorage;
  public
    constructor Create(APersonal: Boolean);
    destructor Destroy; override;

    procedure Write(APart: TSysInfoPart);
    function  Text: string;
  end;

constructor TSysInfoWriter.Create(APersonal: Boolean);
begin
  inherited Create;
  FPersonal := APersonal;
  FOmitted := TStringList.Create;
  FRoot := TJsonObject.Create;
  FRoot.S['createdAt'] := DateToISO8601(Now, False);
end;

destructor TSysInfoWriter.Destroy;
begin
  FRoot.Free;
  FOmitted.Free;
  inherited;
end;

procedure TSysInfoWriter.Personal(ATarget: TJsonObject; const APath, AName, AValue: string);
begin
  if FPersonal then
    ATarget.S[AName] := AValue
  else if FOmitted.IndexOf(APath + '.' + AName) < 0 then
    FOmitted.Add(APath + '.' + AName);
end;

procedure TSysInfoWriter.Personal(ATarget: TJsonObject; const APath, AName: string; const AValues: TArray<string>);
begin
  if not FPersonal then
  begin
    Personal(ATarget, APath, AName, '');
    Exit;
  end;
  var Items := ATarget.A[AName];
  for var Text in AValues do
    Items.Add(Text);
end;

function TSysInfoWriter.Text: string;
begin
  if not FPersonal then
  begin
    var Items := FRoot.A['omitted'];
    for var Name in FOmitted do
      Items.Add(Name);
  end;
  Result := FRoot.ToJSON(False);
end;

procedure TSysInfoWriter.Write(APart: TSysInfoPart);
begin
  case APart of
    sipOS: WriteOS;
    sipMachine: WriteMachine;
    sipCpu: WriteCpu;
    sipMemory: WriteMemory;
    sipDisplay: WriteDisplay;
    sipStorage: WriteStorage;
    sipNetwork: WriteNetwork;
    sipPrinters: WritePrinters;
    sipDevices: WriteDevices;
    sipPrograms: WritePrograms;
    sipPower: WritePower;
    sipSession: WriteSession;
    sipPerformance: WritePerformance;
  end;
end;

procedure TSysInfoWriter.WriteCpu;
const
  ARCHS: array[TCpuArch] of string = ('unknown', 'x86', 'x64', 'arm', 'arm64');
begin
  var Info := TSysInfo.Cpu;
  var Target := FRoot.O['cpu'];
  Target.S['name'] := Info.Name;
  Target.S['vendor'] := Info.Vendor;
  Target.S['identifier'] := Info.Identifier;
  Target.S['arch'] := ARCHS[Info.Arch];
  Target.L['mhz'] := Info.MHz;
  Target.L['sockets'] := Info.Sockets;
  Target.L['cores'] := Info.PhysicalCores;
  Target.L['logical'] := Info.LogicalCount;
  Target.L['l1Kb'] := Info.L1CacheKb;
  Target.L['l2Kb'] := Info.L2CacheKb;
  Target.L['l3Kb'] := Info.L3CacheKb;
end;

procedure TSysInfoWriter.WriteDevices;
begin
  var Items := FRoot.A['devices'];
  for var Info in TSysInfo.Devices do
  begin
    var Target := Items.AddObject;
    Target.S['class'] := Info.ClassName;
    Target.S['description'] := Info.Description;
    Target.S['manufacturer'] := Info.Manufacturer;
    { 블루투스 장치의 것에는 그 장치의 주소가 든다 }
    if Info.HardwareId.StartsWith('BTH', True) then
      Personal(Target, 'devices', 'hardwareId(Bluetooth)', Info.HardwareId)
    else
      Target.S['hardwareId'] := Info.HardwareId;
    Target.B['problem'] := Info.HasProblem;
    { 블루투스 장치에는 "홍길동의 iPhone" 같은 이름이 있다 }
    Personal(Target, 'devices', 'friendlyName', Info.FriendlyName);
  end;
end;

procedure TSysInfoWriter.WriteDisplay;
begin
  var Items := FRoot.A['displays'];
  for var Info in TSysInfo.Displays do
  begin
    var Target := Items.AddObject;
    Target.S['device'] := Info.DeviceName;
    Target.S['adapter'] := Info.AdapterName;
    Target.B['primary'] := Info.IsPrimary;
    Target.L['width'] := Info.Width;
    Target.L['height'] := Info.Height;
    Target.L['refreshHz'] := Info.RefreshHz;
    Target.L['bitsPerPixel'] := Info.BitsPerPixel;
  end;

  Items := FRoot.A['gpus'];
  for var Info in TSysInfo.Gpus do
  begin
    var Target := Items.AddObject;
    Target.S['description'] := Info.Description;
    Target.L['vendorId'] := Info.VendorId;
    Target.L['deviceId'] := Info.DeviceId;
    Target.U['dedicatedVideoMemory'] := Info.DedicatedVideoMemory;
    Target.U['sharedSystemMemory'] := Info.SharedSystemMemory;
    Target.B['software'] := Info.IsSoftware;
  end;

  Items := FRoot.A['monitors'];
  for var Info in TSysInfo.Monitors do
  begin
    var Target := Items.AddObject;
    Target.S['name'] := Info.Name;
    Target.S['manufacturer'] := Info.ManufacturerCode;
    Target.S['product'] := Info.ProductCode;
    Target.L['year'] := Info.ManufactureYear;
    Target.L['widthMm'] := Info.WidthMm;
    Target.L['heightMm'] := Info.HeightMm;
    Personal(Target, 'monitors', 'serialNumber', Info.SerialNumber);
  end;
end;

procedure TSysInfoWriter.WriteMachine;
begin
  var Info := TSysInfo.Machine;
  var Target := FRoot.O['machine'];
  Target.S['manufacturer'] := Info.Manufacturer;
  Target.S['model'] := Info.Model;
  Target.S['version'] := Info.Version;
  Target.S['sku'] := Info.Sku;
  Target.S['family'] := Info.Family;
  Target.S['boardManufacturer'] := Info.BoardManufacturer;
  Target.S['boardProduct'] := Info.BoardProduct;
  Target.S['chassis'] := Info.ChassisType;
  Target.S['biosVendor'] := Info.BiosVendor;
  Target.S['biosVersion'] := Info.BiosVersion;
  Target.S['biosDate'] := Info.BiosDate;
  Target.S['smbios'] := Info.SmbiosVersion;
  Personal(Target, 'machine', 'serialNumber', Info.SerialNumber);
  Personal(Target, 'machine', 'uuid', Info.Uuid);
  Personal(Target, 'machine', 'boardSerial', Info.BoardSerial);
end;

procedure TSysInfoWriter.WriteMemory;
begin
  var Info := TSysInfo.Memory;
  var Target := FRoot.O['memory'];
  Target.U['installed'] := Info.InstalledPhysical;
  Target.U['total'] := Info.TotalPhysical;
  Target.U['available'] := Info.AvailPhysical;
  Target.U['pageFileTotal'] := Info.TotalPageFile;
  Target.U['pageFileAvailable'] := Info.AvailPageFile;
  Target.L['loadPercent'] := Info.LoadPercent;

  var Items := Target.A['modules'];
  for var Module in Info.Modules do
  begin
    var Slot := Items.AddObject;
    Slot.S['locator'] := Module.Locator;
    Slot.S['bank'] := Module.BankLocator;
    Slot.S['manufacturer'] := Module.Manufacturer;
    Slot.S['partNumber'] := Module.PartNumber;
    Slot.S['type'] := Module.MemoryType;
    Slot.S['formFactor'] := Module.FormFactor;
    Slot.L['sizeMb'] := Module.SizeMb;
    Slot.L['speedMts'] := Module.SpeedMts;
    Personal(Slot, 'memory.modules', 'serialNumber', Module.SerialNumber);
  end;
end;

procedure TSysInfoWriter.WriteNetwork;
begin
  var Items := FRoot.A['network'];
  for var Info in TSysInfo.NetAdapters do
  begin
    var Target := Items.AddObject;
    { VPN 처럼 사람이 붙인 이름일 수 있다 }
    Personal(Target, 'network', 'name', Info.FriendlyName);
    Target.S['description'] := Info.Description;
    Target.L['type'] := Info.IfType;
    Target.B['up'] := Info.IsUp;
    Target.B['loopback'] := Info.IsLoopback;
    Target.L['mtu'] := Info.Mtu;
    Target.U['transmitBps'] := Info.TransmitSpeedBps;
    Target.U['receiveBps'] := Info.ReceiveSpeedBps;
    Target.L['addressCount'] := Length(Info.IpAddresses);
    Target.L['gatewayCount'] := Length(Info.Gateways);
    Personal(Target, 'network', 'macAddress', Info.MacAddress);
    Personal(Target, 'network', 'addresses', Info.IpAddresses);
    Personal(Target, 'network', 'gateways', Info.Gateways);
    Personal(Target, 'network', 'dnsServers', Info.DnsServers);
    Personal(Target, 'network', 'dnsSuffix', Info.DnsSuffix);
  end;
end;

procedure TSysInfoWriter.WriteOS;
const
  FIRMWARES: array[TFirmwareType] of string = ('unknown', 'bios', 'uefi');
begin
  var Info := TSysInfo.OS;
  var Target := FRoot.O['os'];
  Target.S['product'] := Info.ProductName;
  Target.S['version'] := Info.VersionText;
  Target.S['displayVersion'] := Info.DisplayVersion;
  Target.S['edition'] := Info.EditionId;
  { 제품 이름은 Windows 11 에서도 "Windows 10" 이다 }
  Target.B['windows11'] := Info.IsWindows11;
  Target.B['server'] := Info.IsServer;
  Target.B['x64'] := Info.Is64Bit;
  Target.S['firmware'] := FIRMWARES[Info.Firmware];
  Target.B['secureBoot'] := Info.SecureBoot;
  if Info.InstallDate > 0 then
    Target.S['installed'] := DateToISO8601(Info.InstallDate, False);
  Target.U['uptimeMs'] := Info.UptimeMs;
  Personal(Target, 'os', 'registeredOwner', Info.RegisteredOwner);
  Personal(Target, 'os', 'registeredOrganization', Info.RegisteredOrganization);
end;

procedure TSysInfoWriter.WritePerformance;
begin
  var Info := TSysInfo.Performance;
  var Target := FRoot.O['performance'];
  Target.L['processes'] := Info.ProcessCount;
  Target.L['threads'] := Info.ThreadCount;
  Target.L['handles'] := Info.HandleCount;
  Target.U['commitTotal'] := Info.CommitTotalBytes;
  Target.U['commitLimit'] := Info.CommitLimitBytes;
  Target.U['kernelPaged'] := Info.KernelPagedBytes;
  Target.U['kernelNonPaged'] := Info.KernelNonPagedBytes;
end;

procedure TSysInfoWriter.WritePower;
begin
  var Info := TSysInfo.Power;
  var Target := FRoot.O['power'];
  Target.B['acPower'] := Info.OnAcPower;
  Target.B['battery'] := Info.HasBattery;
  if Info.HasBattery then
  begin
    Target.I['batteryPercent'] := Info.BatteryPercent;
    Target.B['charging'] := Info.IsCharging;
  end;
  Target.B['saver'] := Info.IsSaverOn;
end;

procedure TSysInfoWriter.WritePrinters;
begin
  var Items := FRoot.A['printers'];
  for var Info in TSysInfo.Printers do
  begin
    var Target := Items.AddObject;
    Target.S['driver'] := Info.DriverName;
    Target.B['default'] := Info.IsDefault;
    Target.B['network'] := Info.IsNetwork;
    Target.B['shared'] := Info.IsShared;
    Target.L['jobs'] := Info.JobCount;
    Target.S['status'] := Info.StatusText;
    { 이름과 포트에는 사람, 서버, 주소가 든다 }
    Personal(Target, 'printers', 'name', Info.Name);
    Personal(Target, 'printers', 'port', Info.PortName);
    Personal(Target, 'printers', 'location', Info.Location);
    Personal(Target, 'printers', 'comment', Info.Comment);
  end;
end;

procedure TSysInfoWriter.WritePrograms;
begin
  var Items := FRoot.A['programs'];
  for var Info in TSysInfo.InstalledPrograms do
  begin
    var Target := Items.AddObject;
    Target.S['name'] := Info.DisplayName;
    Target.S['version'] := Info.DisplayVersion;
    Target.S['publisher'] := Info.Publisher;
    Target.S['installed'] := Info.InstallDate;
    Target.B['perUser'] := Info.IsPerUser;
    Target.B['x86'] := Info.Is32BitOn64;
    { 사용자 폴더의 이름이 든다 }
    Personal(Target, 'programs', 'folder', Info.InstallLocation);
  end;
end;

procedure TSysInfoWriter.WriteSession;
begin
  var Info := TSysInfo.Session;
  var Target := FRoot.O['session'];
  Target.S['locale'] := Info.LocaleName;
  Target.S['timeZone'] := Info.TimeZoneName;
  Target.I['timeZoneBias'] := Info.TimeZoneBiasMinutes;
  Target.B['remote'] := Info.IsRemoteSession;
  Target.B['elevated'] := Info.IsElevated;
  Personal(Target, 'session', 'computer', Info.ComputerName);
  Personal(Target, 'session', 'dnsDomain', Info.DnsDomain);
  Personal(Target, 'session', 'user', Info.UserName);
  Personal(Target, 'session', 'userDomain', Info.UserDomain);
end;

procedure TSysInfoWriter.WriteStorage;
const
  KINDS: array[TDriveKind] of string = ('unknown', 'noRoot', 'removable', 'fixed', 'remote', 'cdrom', 'ramDisk');
begin
  var Items := FRoot.A['drives'];
  for var Info in TSysInfo.Drives do
  begin
    var Target := Items.AddObject;
    Target.S['root'] := Info.Root;
    Target.S['kind'] := KINDS[Info.Kind];
    Target.B['ready'] := Info.IsReady;
    if Info.IsReady then
    begin
      Target.S['fileSystem'] := Info.FileSystem;
      Target.U['total'] := Info.TotalBytes;
      Target.U['free'] := Info.FreeBytes;
    end;
    Personal(Target, 'drives', 'volumeName', Info.VolumeName);
    Personal(Target, 'drives', 'serialNumber', IntToHex(Info.SerialNumber, 8));
  end;

  Items := FRoot.A['disks'];
  for var Info in TSysInfo.StorageDevices do
  begin
    var Target := Items.AddObject;
    Target.L['number'] := Info.Index;
    Target.S['vendor'] := Info.VendorId;
    Target.S['product'] := Info.ProductId;
    Target.S['revision'] := Info.ProductRevision;
    Target.S['bus'] := Info.BusType;
    Target.U['size'] := Info.SizeBytes;
    Target.B['removable'] := Info.IsRemovable;
    Personal(Target, 'disks', 'serialNumber', Info.SerialNumber);
  end;
end;

class function TSysInfo.UsbDevices: TArray<TUsbDevice>;
begin
  Result := ReadUsbDevices;
end;

class function TSysInfo.AudioDevices: TArray<TAudioEndpoint>;
begin
  Result := ReadAudioDevices;
end;

class function TSysInfo.ToJson(AParts: TSysInfoParts; APersonal: Boolean): string;
begin
  var Writer := TSysInfoWriter.Create(APersonal);
  try
    for var Part in AParts do
      Writer.Write(Part);
    Result := Writer.Text;
  finally
    Writer.Free;
  end;
end;
{$ENDREGION}

initialization
  GSmbiosLock := TObject.Create;

finalization
  GSmbiosLock.Free;

end.
