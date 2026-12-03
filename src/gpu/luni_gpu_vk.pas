unit luni_gpu_vk;

{$mode objfpc}{$H+}

{ Dynamic Vulkan 1.x loader, physical device enumeration, logical device, queue,
  command pool, SPIR-V shader modules, pipeline layout, and host-visible
  128-byte TLuniInstance staging buffer for Luni (crates/rune-gpu contract).
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Math, ctypes, dynlibs,
  luni_render_types, luni_staging;

type
  TVkProbeInfo = record
    Available: Boolean;
    MajorVersion: Word;
    MinorVersion: Word;
    PatchVersion: Word;
    HasGetInstanceProcAddr: Boolean;
    DeviceCount: LongWord;
    DeviceName: string;
    VendorId: LongWord;
    DeviceTypeStr: string;
  end;

  TVkHandle64 = cuint64;

  TVkUberContext = class
  private
    FLib: TLibHandle;
    FInitialized: Boolean;
    FLastError: string;
    FInstance: Pointer;
    FPhysicalDevice: Pointer;
    FDevice: Pointer;
    FQueue: Pointer;
    FGraphicsFamily: cuint32;
    FCommandPool: TVkHandle64;
    FVertModule: TVkHandle64;
    FFragModule: TVkHandle64;
    FPipelineLayout: TVkHandle64;
    FInstanceBuffer: TVkHandle64;
    FInstanceMemory: TVkHandle64;
    FBufferCapacity: LongWord;
    FDeviceName: string;

    FDestroyInstance: procedure(Instance: Pointer; pAllocator: Pointer); cdecl;
    FDestroyDevice: procedure(Device: Pointer; pAllocator: Pointer); cdecl;
    FDestroyCommandPool: procedure(Device: Pointer; CommandPool: TVkHandle64; pAllocator: Pointer); cdecl;
    FDestroyShaderModule: procedure(Device: Pointer; ShaderModule: TVkHandle64; pAllocator: Pointer); cdecl;
    FDestroyPipelineLayout: procedure(Device: Pointer; PipelineLayout: TVkHandle64; pAllocator: Pointer); cdecl;
    FDestroyBuffer: procedure(Device: Pointer; Buffer: TVkHandle64; pAllocator: Pointer); cdecl;
    FFreeMemory: procedure(Device: Pointer; Memory: TVkHandle64; pAllocator: Pointer); cdecl;
    FMapMemory: function(Device: Pointer; Memory: TVkHandle64; Offset, Size: cuint64;
      Flags: cuint32; out ppData: Pointer): cint32; cdecl;
    FUnmapMemory: procedure(Device: Pointer; Memory: TVkHandle64); cdecl;
    FCreateBuffer: function(Device: Pointer; pCreateInfo: Pointer; pAllocator: Pointer;
      out pBuffer: TVkHandle64): cint32; cdecl;
    FGetBufferMemoryRequirements: procedure(Device: Pointer; Buffer: TVkHandle64;
      pMemoryRequirements: Pointer); cdecl;
    FAllocateMemory: function(Device: Pointer; pAllocateInfo: Pointer; pAllocator: Pointer;
      out pMemory: TVkHandle64): cint32; cdecl;
    FBindBufferMemory: function(Device: Pointer; Buffer, Memory: TVkHandle64;
      MemoryOffset: cuint64): cint32; cdecl;
    FGetPhysicalDeviceMemoryProperties: procedure(PhysicalDevice: Pointer; pProperties: Pointer); cdecl;
    FDeviceWaitIdle: function(Device: Pointer): cint32; cdecl;

    function FindMemoryType(TypeBits: cuint32; ReqFlags: cuint32): cint32;
    function EnsureInstanceBuffer(Count: LongWord): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function InitVulkan: Boolean;
    function UploadInstances(const Instances: TLuniInstanceArray): Boolean;
    property Initialized: Boolean read FInitialized;
    property LastError: string read FLastError;
    property DeviceName: string read FDeviceName;
    property GraphicsQueueFamily: cuint32 read FGraphicsFamily;
    property VertModuleHandle: TVkHandle64 read FVertModule;
    property FragModuleHandle: TVkHandle64 read FFragModule;
    property PipelineLayoutHandle: TVkHandle64 read FPipelineLayout;
    property CommandPoolHandle: TVkHandle64 read FCommandPool;
    property InstanceBufferHandle: TVkHandle64 read FInstanceBuffer;
    property BufferCapacity: LongWord read FBufferCapacity;
  end;

function ProbeVulkanCapability: TVkProbeInfo;
function FormatVulkanVersion(const Info: TVkProbeInfo): string;

implementation

{$I luni_gpu_vk_spv.inc}

const
  VK_STRUCTURE_TYPE_APPLICATION_INFO = 0;
  VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO = 1;
  VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO = 2;
  VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO = 3;
  VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO = 5;
  VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO = 12;
  VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO = 16;
  VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO = 30;
  VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO = 39;
  VK_QUEUE_GRAPHICS_BIT = $00000001;
  VK_BUFFER_USAGE_VERTEX_BUFFER_BIT = $00000080;
  VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT = $00000002;
  VK_MEMORY_PROPERTY_HOST_COHERENT_BIT = $00000004;
  VK_SHADER_STAGE_VERTEX_BIT = $00000001;
  VK_MAX_PHYSICAL_DEVICE_NAME_SIZE = 256;
  VK_UUID_SIZE = 16;

type
  TVkApplicationInfo = record
    sType: cint32;
    pNext: Pointer;
    pApplicationName: PAnsiChar;
    applicationVersion: cuint32;
    pEngineName: PAnsiChar;
    engineVersion: cuint32;
    apiVersion: cuint32;
  end;

  TVkInstanceCreateInfo = record
    sType: cint32;
    pNext: Pointer;
    flags: cuint32;
    pApplicationInfo: ^TVkApplicationInfo;
    enabledLayerCount: cuint32;
    ppEnabledLayerNames: PPAnsiChar;
    enabledExtensionCount: cuint32;
    ppEnabledExtensionNames: PPAnsiChar;
  end;

  TVkDeviceQueueCreateInfo = record
    sType: cint32;
    pNext: Pointer;
    flags: cuint32;
    queueFamilyIndex: cuint32;
    queueCount: cuint32;
    pQueuePriorities: pcfloat;
  end;

  TVkDeviceCreateInfo = record
    sType: cint32;
    pNext: Pointer;
    flags: cuint32;
    queueCreateInfoCount: cuint32;
    pQueueCreateInfos: ^TVkDeviceQueueCreateInfo;
    enabledLayerCount: cuint32;
    ppEnabledLayerNames: PPAnsiChar;
    enabledExtensionCount: cuint32;
    ppEnabledExtensionNames: PPAnsiChar;
    pEnabledFeatures: Pointer;
  end;

  TVkExtent3D = record
    width, height, depth: cuint32;
  end;

  TVkQueueFamilyProperties = record
    queueFlags: cuint32;
    queueCount: cuint32;
    timestampValidBits: cuint32;
    minImageTransferGranularity: TVkExtent3D;
  end;

  TVkMemoryType = record
    propertyFlags: cuint32;
    heapIndex: cuint32;
  end;

  TVkMemoryHeap = record
    size: cuint64;
    flags: cuint32;
  end;

  TVkPhysicalDeviceMemoryProperties = record
    memoryTypeCount: cuint32;
    memoryTypes: array[0..31] of TVkMemoryType;
    memoryHeapCount: cuint32;
    memoryHeaps: array[0..15] of TVkMemoryHeap;
  end;

  TVkMemoryRequirements = record
    size: cuint64;
    alignment: cuint64;
    memoryTypeBits: cuint32;
  end;

  TVkBufferCreateInfo = record
    sType: cint32;
    pNext: Pointer;
    flags: cuint32;
    size: cuint64;
    usage: cuint32;
    sharingMode: cint32;
    queueFamilyIndexCount: cuint32;
    pQueueFamilyIndices: pcuint32;
  end;

  TVkMemoryAllocateInfo = record
    sType: cint32;
    pNext: Pointer;
    allocationSize: cuint64;
    memoryTypeIndex: cuint32;
  end;

  TVkShaderModuleCreateInfo = record
    sType: cint32;
    pNext: Pointer;
    flags: cuint32;
    codeSize: NativeUInt;
    pCode: pcuint32;
  end;

  TVkPushConstantRange = record
    stageFlags: cuint32;
    offset: cuint32;
    size: cuint32;
  end;

  TVkPipelineLayoutCreateInfo = record
    sType: cint32;
    pNext: Pointer;
    flags: cuint32;
    setLayoutCount: cuint32;
    pSetLayouts: Pointer;
    pushConstantRangeCount: cuint32;
    pPushConstantRanges: ^TVkPushConstantRange;
  end;

  TVkCommandPoolCreateInfo = record
    sType: cint32;
    pNext: Pointer;
    flags: cuint32;
    queueFamilyIndex: cuint32;
  end;

  TVkPhysicalDeviceProperties = packed record
    apiVersion: cuint32;
    driverVersion: cuint32;
    vendorID: cuint32;
    deviceID: cuint32;
    deviceType: cint32;
    deviceName: array[0..VK_MAX_PHYSICAL_DEVICE_NAME_SIZE - 1] of AnsiChar;
    pipelineCacheUUID: array[0..VK_UUID_SIZE - 1] of Byte;
    limits: array[0..503] of Byte;
    sparseProperties: array[0..19] of Byte;
  end;

function VkDeviceTypeToStr(T: cint32): string;
begin
  case T of
    1: Result := 'integrated-gpu';
    2: Result := 'discrete-gpu';
    3: Result := 'virtual-gpu';
    4: Result := 'cpu';
  else
    Result := 'other';
  end;
end;

function ProbeVulkanCapability: TVkProbeInfo;
type
  TVkEnumerateInstanceVersionFn = function(out ApiVersion: cuint32): cint32; cdecl;
  TVkCreateInstanceFn = function(pCreateInfo: Pointer; pAllocator: Pointer; out pInstance: Pointer): cint32; cdecl;
  TVkDestroyInstanceFn = procedure(Instance: Pointer; pAllocator: Pointer); cdecl;
  TVkEnumeratePhysicalDevicesFn = function(Instance: Pointer; var pPhysicalDeviceCount: cuint32; pPhysicalDevices: PPointer): cint32; cdecl;
  TVkGetPhysicalDevicePropertiesFn = procedure(PhysicalDevice: Pointer; pProperties: Pointer); cdecl;
var
  Lib: TLibHandle;
  GetProcAddr: Pointer;
  EnumVerFn: TVkEnumerateInstanceVersionFn;
  CreateInstFn: TVkCreateInstanceFn;
  DestroyInstFn: TVkDestroyInstanceFn;
  EnumPhysFn: TVkEnumeratePhysicalDevicesFn;
  GetPropsFn: TVkGetPhysicalDevicePropertiesFn;
  RawVer, DevCount: cuint32;
  AppInfo: TVkApplicationInfo;
  InstInfo: TVkInstanceCreateInfo;
  VkInst: Pointer;
  PhysDevs: array[0..7] of Pointer;
  Props: TVkPhysicalDeviceProperties;
begin
  Result := Default(TVkProbeInfo);
  Lib := LoadLibrary('libvulkan.so.1');
  if Lib = NilHandle then Exit;
  try
    GetProcAddr := GetProcedureAddress(Lib, 'vkGetInstanceProcAddr');
    Result.HasGetInstanceProcAddr := GetProcAddr <> nil;
    Pointer(EnumVerFn) := GetProcedureAddress(Lib, 'vkEnumerateInstanceVersion');
    if Assigned(EnumVerFn) and (EnumVerFn(RawVer) = 0) then
    begin
      Result.MajorVersion := Word((RawVer shr 22) and $7F);
      Result.MinorVersion := Word((RawVer shr 12) and $3FF);
      Result.PatchVersion := Word(RawVer and $FFF);
      Result.Available := True;
    end
    else if Result.HasGetInstanceProcAddr then
    begin
      Result.MajorVersion := 1;
      Result.MinorVersion := 0;
      Result.PatchVersion := 0;
      Result.Available := True;
    end;

    Pointer(CreateInstFn) := GetProcedureAddress(Lib, 'vkCreateInstance');
    Pointer(DestroyInstFn) := GetProcedureAddress(Lib, 'vkDestroyInstance');
    Pointer(EnumPhysFn) := GetProcedureAddress(Lib, 'vkEnumeratePhysicalDevices');
    Pointer(GetPropsFn) := GetProcedureAddress(Lib, 'vkGetPhysicalDeviceProperties');
    if Result.Available and Assigned(CreateInstFn) and Assigned(DestroyInstFn) and
       Assigned(EnumPhysFn) and Assigned(GetPropsFn) then
    begin
      FillChar(AppInfo, SizeOf(AppInfo), 0);
      AppInfo.sType := VK_STRUCTURE_TYPE_APPLICATION_INFO;
      AppInfo.pApplicationName := 'LuniProbe';
      AppInfo.applicationVersion := 1;
      AppInfo.pEngineName := 'Luni';
      AppInfo.engineVersion := 1;
      AppInfo.apiVersion := (1 shl 22);

      FillChar(InstInfo, SizeOf(InstInfo), 0);
      InstInfo.sType := VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO;
      InstInfo.pApplicationInfo := @AppInfo;

      VkInst := nil;
      if CreateInstFn(@InstInfo, nil, VkInst) = 0 then
      try
        DevCount := 0;
        if (EnumPhysFn(VkInst, DevCount, nil) = 0) and (DevCount > 0) then
        begin
          if DevCount > 8 then DevCount := 8;
          if EnumPhysFn(VkInst, DevCount, @PhysDevs[0]) = 0 then
          begin
            Result.DeviceCount := DevCount;
            FillChar(Props, SizeOf(Props), 0);
            GetPropsFn(PhysDevs[0], @Props);
            Result.VendorId := Props.vendorID;
            Result.DeviceName := string(PAnsiChar(@Props.deviceName[0]));
            Result.DeviceTypeStr := VkDeviceTypeToStr(Props.deviceType);
          end;
        end;
      finally
        DestroyInstFn(VkInst, nil);
      end;
    end;
  finally
    UnloadLibrary(Lib);
  end;
end;

function FormatVulkanVersion(const Info: TVkProbeInfo): string;
begin
  if not Info.Available then Exit('unavailable');
  if Info.DeviceName <> '' then
    Result := Format('%d.%d.%d (%s [%s])',
      [Info.MajorVersion, Info.MinorVersion, Info.PatchVersion, Info.DeviceName, Info.DeviceTypeStr])
  else
    Result := Format('%d.%d.%d', [Info.MajorVersion, Info.MinorVersion, Info.PatchVersion]);
end;

constructor TVkUberContext.Create;
begin
  inherited Create;
  FLib := NilHandle;
  FInitialized := False;
end;

destructor TVkUberContext.Destroy;
begin
  if FDevice <> nil then
  begin
    if Assigned(FDeviceWaitIdle) then FDeviceWaitIdle(FDevice);
    if (FInstanceBuffer <> 0) and Assigned(FDestroyBuffer) then
      FDestroyBuffer(FDevice, FInstanceBuffer, nil);
    if (FInstanceMemory <> 0) and Assigned(FFreeMemory) then
      FFreeMemory(FDevice, FInstanceMemory, nil);
    if (FPipelineLayout <> 0) and Assigned(FDestroyPipelineLayout) then
      FDestroyPipelineLayout(FDevice, FPipelineLayout, nil);
    if (FVertModule <> 0) and Assigned(FDestroyShaderModule) then
      FDestroyShaderModule(FDevice, FVertModule, nil);
    if (FFragModule <> 0) and Assigned(FDestroyShaderModule) then
      FDestroyShaderModule(FDevice, FFragModule, nil);
    if (FCommandPool <> 0) and Assigned(FDestroyCommandPool) then
      FDestroyCommandPool(FDevice, FCommandPool, nil);
    if Assigned(FDestroyDevice) then FDestroyDevice(FDevice, nil);
  end;
  if (FInstance <> nil) and Assigned(FDestroyInstance) then
    FDestroyInstance(FInstance, nil);
  if FLib <> NilHandle then
    UnloadLibrary(FLib);
  inherited Destroy;
end;

function TVkUberContext.FindMemoryType(TypeBits: cuint32; ReqFlags: cuint32): cint32;
var
  MemProps: TVkPhysicalDeviceMemoryProperties;
  I: cuint32;
begin
  Result := -1;
  if (FPhysicalDevice = nil) or (not Assigned(FGetPhysicalDeviceMemoryProperties)) then Exit;
  FillChar(MemProps, SizeOf(MemProps), 0);
  FGetPhysicalDeviceMemoryProperties(FPhysicalDevice, @MemProps);
  for I := 0 to MemProps.memoryTypeCount - 1 do
    if ((TypeBits and (1 shl I)) <> 0) and
       ((MemProps.memoryTypes[I].propertyFlags and ReqFlags) = ReqFlags) then
      Exit(cint32(I));
end;

function TVkUberContext.EnsureInstanceBuffer(Count: LongWord): Boolean;
var
  BufInfo: TVkBufferCreateInfo;
  Reqs: TVkMemoryRequirements;
  AllocInfo: TVkMemoryAllocateInfo;
  MemIdx: cint32;
  ByteSize: cuint64;
begin
  if (Count <= FBufferCapacity) and (FInstanceBuffer <> 0) then Exit(True);
  FBufferCapacity := NextCapPow2(Max(64, FBufferCapacity), Count);
  ByteSize := cuint64(FBufferCapacity) * SizeOf(TLuniInstance);

  if FInstanceBuffer <> 0 then FDestroyBuffer(FDevice, FInstanceBuffer, nil);
  if FInstanceMemory <> 0 then FFreeMemory(FDevice, FInstanceMemory, nil);
  FInstanceBuffer := 0;
  FInstanceMemory := 0;

  FillChar(BufInfo, SizeOf(BufInfo), 0);
  BufInfo.sType := VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO;
  BufInfo.size := ByteSize;
  BufInfo.usage := VK_BUFFER_USAGE_VERTEX_BUFFER_BIT;
  BufInfo.sharingMode := 0;
  if FCreateBuffer(FDevice, @BufInfo, nil, FInstanceBuffer) <> 0 then
  begin
    FLastError := 'vkCreateBuffer failed';
    Exit(False);
  end;

  FillChar(Reqs, SizeOf(Reqs), 0);
  FGetBufferMemoryRequirements(FDevice, FInstanceBuffer, @Reqs);
  MemIdx := FindMemoryType(Reqs.memoryTypeBits,
    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT or VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
  if MemIdx < 0 then
  begin
    FLastError := 'No host-visible coherent Vulkan memory type';
    Exit(False);
  end;

  FillChar(AllocInfo, SizeOf(AllocInfo), 0);
  AllocInfo.sType := VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO;
  AllocInfo.allocationSize := Reqs.size;
  AllocInfo.memoryTypeIndex := cuint32(MemIdx);
  if FAllocateMemory(FDevice, @AllocInfo, nil, FInstanceMemory) <> 0 then
  begin
    FLastError := 'vkAllocateMemory failed';
    Exit(False);
  end;

  Result := FBindBufferMemory(FDevice, FInstanceBuffer, FInstanceMemory, 0) = 0;
  if not Result then FLastError := 'vkBindBufferMemory failed';
end;

function TVkUberContext.InitVulkan: Boolean;
type
  TVkCreateInstanceFn = function(pCreateInfo, pAllocator: Pointer; out pInstance: Pointer): cint32; cdecl;
  TVkEnumPhysFn = function(Instance: Pointer; var Count: cuint32; Devs: PPointer): cint32; cdecl;
  TVkGetPhysPropsFn = procedure(PhysDev: Pointer; Props: Pointer); cdecl;
  TVkGetQueueFamFn = procedure(PhysDev: Pointer; var Count: cuint32; Props: Pointer); cdecl;
  TVkCreateDevFn = function(PhysDev: Pointer; pCreateInfo, pAllocator: Pointer; out pDevice: Pointer): cint32; cdecl;
  TVkGetDevQueueFn = procedure(Device: Pointer; QueueFam, QueueIdx: cuint32; out Queue: Pointer); cdecl;
  TVkCreateCmdPoolFn = function(Device: Pointer; pCreateInfo, pAllocator: Pointer; out Pool: TVkHandle64): cint32; cdecl;
  TVkCreateShaderFn = function(Device: Pointer; pCreateInfo, pAllocator: Pointer; out ModH: TVkHandle64): cint32; cdecl;
  TVkCreatePipeLayFn = function(Device: Pointer; pCreateInfo, pAllocator: Pointer; out Lay: TVkHandle64): cint32; cdecl;
var
  CreateInst: TVkCreateInstanceFn;
  EnumPhys: TVkEnumPhysFn;
  GetProps: TVkGetPhysPropsFn;
  GetQueueFam: TVkGetQueueFamFn;
  CreateDev: TVkCreateDevFn;
  GetDevQueue: TVkGetDevQueueFn;
  CreateCmdPool: TVkCreateCmdPoolFn;
  CreateShader: TVkCreateShaderFn;
  CreatePipeLay: TVkCreatePipeLayFn;

  AppInfo: TVkApplicationInfo;
  InstInfo: TVkInstanceCreateInfo;
  PhysDevs: array[0..7] of Pointer;
  DevProps: TVkPhysicalDeviceProperties;
  QProps: array[0..15] of TVkQueueFamilyProperties;
  QInfo: TVkDeviceQueueCreateInfo;
  DevInfo: TVkDeviceCreateInfo;
  PoolInfo: TVkCommandPoolCreateInfo;
  VertInfo, FragInfo: TVkShaderModuleCreateInfo;
  PushRange: TVkPushConstantRange;
  LayoutInfo: TVkPipelineLayoutCreateInfo;
  DevCount, QCount, I: cuint32;
  Prio: cfloat;
  FoundGfx: Boolean;
begin
  if FInitialized then Exit(True);
  FLib := LoadLibrary('libvulkan.so.1');
  if FLib = NilHandle then
  begin
    FLastError := 'libvulkan.so.1 unavailable';
    Exit(False);
  end;

  Pointer(CreateInst) := GetProcedureAddress(FLib, 'vkCreateInstance');
  Pointer(FDestroyInstance) := GetProcedureAddress(FLib, 'vkDestroyInstance');
  Pointer(EnumPhys) := GetProcedureAddress(FLib, 'vkEnumeratePhysicalDevices');
  Pointer(GetProps) := GetProcedureAddress(FLib, 'vkGetPhysicalDeviceProperties');
  Pointer(GetQueueFam) := GetProcedureAddress(FLib, 'vkGetPhysicalDeviceQueueFamilyProperties');
  Pointer(CreateDev) := GetProcedureAddress(FLib, 'vkCreateDevice');
  Pointer(FDestroyDevice) := GetProcedureAddress(FLib, 'vkDestroyDevice');
  Pointer(GetDevQueue) := GetProcedureAddress(FLib, 'vkGetDeviceQueue');
  Pointer(CreateCmdPool) := GetProcedureAddress(FLib, 'vkCreateCommandPool');
  Pointer(FDestroyCommandPool) := GetProcedureAddress(FLib, 'vkDestroyCommandPool');
  Pointer(CreateShader) := GetProcedureAddress(FLib, 'vkCreateShaderModule');
  Pointer(FDestroyShaderModule) := GetProcedureAddress(FLib, 'vkDestroyShaderModule');
  Pointer(CreatePipeLay) := GetProcedureAddress(FLib, 'vkCreatePipelineLayout');
  Pointer(FDestroyPipelineLayout) := GetProcedureAddress(FLib, 'vkDestroyPipelineLayout');
  Pointer(FCreateBuffer) := GetProcedureAddress(FLib, 'vkCreateBuffer');
  Pointer(FDestroyBuffer) := GetProcedureAddress(FLib, 'vkDestroyBuffer');
  Pointer(FGetBufferMemoryRequirements) := GetProcedureAddress(FLib, 'vkGetBufferMemoryRequirements');
  Pointer(FAllocateMemory) := GetProcedureAddress(FLib, 'vkAllocateMemory');
  Pointer(FFreeMemory) := GetProcedureAddress(FLib, 'vkFreeMemory');
  Pointer(FBindBufferMemory) := GetProcedureAddress(FLib, 'vkBindBufferMemory');
  Pointer(FMapMemory) := GetProcedureAddress(FLib, 'vkMapMemory');
  Pointer(FUnmapMemory) := GetProcedureAddress(FLib, 'vkUnmapMemory');
  Pointer(FGetPhysicalDeviceMemoryProperties) := GetProcedureAddress(FLib, 'vkGetPhysicalDeviceMemoryProperties');
  Pointer(FDeviceWaitIdle) := GetProcedureAddress(FLib, 'vkDeviceWaitIdle');

  if not (Assigned(CreateInst) and Assigned(EnumPhys) and Assigned(CreateDev) and
          Assigned(CreateShader) and Assigned(CreatePipeLay) and Assigned(FCreateBuffer)) then
  begin
    FLastError := 'Required Vulkan core symbols missing';
    Exit(False);
  end;

  FillChar(AppInfo, SizeOf(AppInfo), 0);
  AppInfo.sType := VK_STRUCTURE_TYPE_APPLICATION_INFO;
  AppInfo.pApplicationName := 'LuniVkUber';
  AppInfo.applicationVersion := 1;
  AppInfo.pEngineName := 'Luni';
  AppInfo.engineVersion := 1;
  AppInfo.apiVersion := (1 shl 22);

  FillChar(InstInfo, SizeOf(InstInfo), 0);
  InstInfo.sType := VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO;
  InstInfo.pApplicationInfo := @AppInfo;
  if CreateInst(@InstInfo, nil, FInstance) <> 0 then
  begin
    FLastError := 'vkCreateInstance failed';
    Exit(False);
  end;

  DevCount := 0;
  if (EnumPhys(FInstance, DevCount, nil) <> 0) or (DevCount = 0) then
  begin
    FLastError := 'No Vulkan physical devices';
    Exit(False);
  end;
  if DevCount > 8 then DevCount := 8;
  EnumPhys(FInstance, DevCount, @PhysDevs[0]);
  FPhysicalDevice := PhysDevs[0];
  FillChar(DevProps, SizeOf(DevProps), 0);
  GetProps(FPhysicalDevice, @DevProps);
  FDeviceName := string(PAnsiChar(@DevProps.deviceName[0]));

  QCount := 0;
  GetQueueFam(FPhysicalDevice, QCount, nil);
  if QCount > 16 then QCount := 16;
  GetQueueFam(FPhysicalDevice, QCount, @QProps[0]);
  FoundGfx := False;
  for I := 0 to QCount - 1 do
    if (QProps[I].queueFlags and VK_QUEUE_GRAPHICS_BIT) <> 0 then
    begin
      FGraphicsFamily := I;
      FoundGfx := True;
      Break;
    end;
  if not FoundGfx then
  begin
    FLastError := 'No Vulkan graphics queue family';
    Exit(False);
  end;

  Prio := 1.0;
  FillChar(QInfo, SizeOf(QInfo), 0);
  QInfo.sType := VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO;
  QInfo.queueFamilyIndex := FGraphicsFamily;
  QInfo.queueCount := 1;
  QInfo.pQueuePriorities := @Prio;

  FillChar(DevInfo, SizeOf(DevInfo), 0);
  DevInfo.sType := VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO;
  DevInfo.queueCreateInfoCount := 1;
  DevInfo.pQueueCreateInfos := @QInfo;
  if CreateDev(FPhysicalDevice, @DevInfo, nil, FDevice) <> 0 then
  begin
    FLastError := 'vkCreateDevice failed';
    Exit(False);
  end;
  GetDevQueue(FDevice, FGraphicsFamily, 0, FQueue);

  FillChar(PoolInfo, SizeOf(PoolInfo), 0);
  PoolInfo.sType := VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO;
  PoolInfo.queueFamilyIndex := FGraphicsFamily;
  if CreateCmdPool(FDevice, @PoolInfo, nil, FCommandPool) <> 0 then
  begin
    FLastError := 'vkCreateCommandPool failed';
    Exit(False);
  end;

  FillChar(VertInfo, SizeOf(VertInfo), 0);
  VertInfo.sType := VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO;
  VertInfo.codeSize := SizeOf(VK_UBER_VERT_SPV);
  VertInfo.pCode := @VK_UBER_VERT_SPV[0];
  if CreateShader(FDevice, @VertInfo, nil, FVertModule) <> 0 then
  begin
    FLastError := 'vkCreateShaderModule(vert) failed';
    Exit(False);
  end;

  FillChar(FragInfo, SizeOf(FragInfo), 0);
  FragInfo.sType := VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO;
  FragInfo.codeSize := SizeOf(VK_UBER_FRAG_SPV);
  FragInfo.pCode := @VK_UBER_FRAG_SPV[0];
  if CreateShader(FDevice, @FragInfo, nil, FFragModule) <> 0 then
  begin
    FLastError := 'vkCreateShaderModule(frag) failed';
    Exit(False);
  end;

  PushRange.stageFlags := VK_SHADER_STAGE_VERTEX_BIT;
  PushRange.offset := 0;
  PushRange.size := 8;
  FillChar(LayoutInfo, SizeOf(LayoutInfo), 0);
  LayoutInfo.sType := VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO;
  LayoutInfo.pushConstantRangeCount := 1;
  LayoutInfo.pPushConstantRanges := @PushRange;
  if CreatePipeLay(FDevice, @LayoutInfo, nil, FPipelineLayout) <> 0 then
  begin
    FLastError := 'vkCreatePipelineLayout failed';
    Exit(False);
  end;

  if not EnsureInstanceBuffer(64) then Exit(False);

  FInitialized := True;
  Result := True;
end;

function TVkUberContext.UploadInstances(const Instances: TLuniInstanceArray): Boolean;
var
  N: LongWord;
  MappedPtr: Pointer;
begin
  if not FInitialized then Exit(False);
  N := Length(Instances);
  if N = 0 then Exit(True);
  if not EnsureInstanceBuffer(N) then Exit(False);
  MappedPtr := nil;
  if FMapMemory(FDevice, FInstanceMemory, 0, cuint64(N) * SizeOf(TLuniInstance), 0, MappedPtr) <> 0 then
  begin
    FLastError := 'vkMapMemory failed';
    Exit(False);
  end;
  Move(Instances[0], MappedPtr^, N * SizeOf(TLuniInstance));
  FUnmapMemory(FDevice, FInstanceMemory);
  Result := True;
end;

end.
