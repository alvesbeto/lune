unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/diagnostic.rs — enums, message truncation, dedup planner. }

interface

uses
  SysUtils, Classes, SyncObjs;

const
  MAX_DIAGNOSTIC_MESSAGE_BYTES = 512;
  MAX_DISTINCT_PER_CODE = 16;

type
  TDiagnosticSeverity = (dsDegraded, dsError, dsFatal);
  TDiagnosticSubsystem = (dssGpu, dssSurface, dssShader, dssOverlay, dssImage);
  TDiagnosticCode = (
    dcGpuBackendFeatureMissing,
    dcGpuBackendUnavailable,
    dcGpuBackendOsUnsupported,
    dcGpuBackendFeatureFallback,
    dcGpuNoAdapter,
    dcGpuAdapterFallback,
    dcGpuDirectVulkanFallback,
    dcGpuDeviceLost,
    dcGpuUncapturedError,
    dcGpuSoftwareFallback,
    dcGpuSurfaceReplaceRetry,
    dcGpuSurfaceGiveUp,
    dcDiagnosticsMuted
  );
  TDedupDecision = (ddEmit, ddMute, ddSuppress);

  TCodeBucket = record
    Code: TDiagnosticCode;
    SeenWindow: TStringList;
    SeenMessage: TStringList;
    Delivered: Integer;
    Silenced: Boolean;
  end;

  TDiagnosticDedup = record
    Buckets: array of TCodeBucket;
  end;

function DiagnosticSeverityAsStr(S: TDiagnosticSeverity): string;
function DiagnosticSubsystemAsStr(S: TDiagnosticSubsystem): string;
function DiagnosticCodeAsStr(C: TDiagnosticCode): string;
function DiagnosticCodeIsDiscrete(C: TDiagnosticCode): Boolean;

function TruncateToBytes(const Text: string; MaxBytes: Integer): string;
function TruncateMessage(const Message, Fallback: string): string;

procedure DiagnosticDedupInit(out D: TDiagnosticDedup);
procedure DiagnosticDedupDone(var D: TDiagnosticDedup);
procedure DiagnosticDedupClearCode(var D: TDiagnosticDedup; Code: TDiagnosticCode);
function DiagnosticDedupCheck(var D: TDiagnosticDedup; Code: TDiagnosticCode;
  const WindowKey, Message: string): TDedupDecision;

type
  TDiagnosticNotify = procedure(Code: TDiagnosticCode; const Msg: string);

procedure SetDiagnosticHook(Notify: TDiagnosticNotify);
procedure ClearDiagnosticHook;
procedure EmitDiagnostic(Code: TDiagnosticCode; const WindowKey, Message, Fallback: string);
function TapDiagnostics(Notify: TDiagnosticNotify): Integer;
procedure ReleaseDiagnosticTap(TapId: Integer);
function EmitProbeHookDeliveries: Integer;
function EmitProbeTapDeliveries: Integer;

implementation

type
  TTapEntry = record
    Id: Integer;
    Notify: TDiagnosticNotify;
    Dedup: TDiagnosticDedup;
  end;

var
  GHook: TDiagnosticNotify;
  GHookDedup: TDiagnosticDedup;
  GTaps: array of TTapEntry;
  GNextTapId: Integer;
  GHookInit: Boolean;
  GInEmit: Boolean;
  GDiagLock: TCriticalSection;
  GNotifyCount: Integer;

procedure CountingHook(Code: TDiagnosticCode; const Msg: string);
begin
  Inc(GNotifyCount);
end;

procedure EnsureDiagLock;
begin
  if not GHookInit then
  begin
    GDiagLock := TCriticalSection.Create;
    DiagnosticDedupInit(GHookDedup);
    GHookInit := True;
  end;
end;

procedure SetDiagnosticHook(Notify: TDiagnosticNotify);
begin
  EnsureDiagLock;
  GDiagLock.Acquire;
  try
    DiagnosticDedupDone(GHookDedup);
    DiagnosticDedupInit(GHookDedup);
    GHook := Notify;
  finally
    GDiagLock.Release;
  end;
end;

procedure ClearDiagnosticHook;
begin
  EnsureDiagLock;
  GDiagLock.Acquire;
  try
    GHook := nil;
    DiagnosticDedupDone(GHookDedup);
    DiagnosticDedupInit(GHookDedup);
  finally
    GDiagLock.Release;
  end;
end;

procedure EmitAllTaps(Code: TDiagnosticCode; const Msg: string);
var
  I: Integer;
  Dec: TDedupDecision;
begin
  for I := 0 to High(GTaps) do
    if GTaps[I].Notify <> nil then
    begin
      Dec := DiagnosticDedupCheck(GTaps[I].Dedup, Code, '', Msg);
      if Dec = ddEmit then
        GTaps[I].Notify(Code, Msg);
    end;
end;

procedure EmitDiagnostic(Code: TDiagnosticCode; const WindowKey, Message, Fallback: string);
var
  Msg: string;
  Dec: TDedupDecision;
begin
  EnsureDiagLock;
  if (GHook = nil) and (Length(GTaps) = 0) then Exit;
  if GInEmit then Exit;
  Msg := TruncateMessage(Message, Fallback);
  GDiagLock.Acquire;
  try
    GInEmit := True;
    try
      if GHook <> nil then
      begin
        Dec := DiagnosticDedupCheck(GHookDedup, Code, WindowKey, Msg);
        if Dec = ddEmit then
          GHook(Code, Msg);
      end;
      EmitAllTaps(Code, Msg);
    finally
      GInEmit := False;
    end;
  finally
    GDiagLock.Release;
  end;
end;

function TapDiagnostics(Notify: TDiagnosticNotify): Integer;
var
  N: Integer;
begin
  EnsureDiagLock;
  GDiagLock.Acquire;
  try
    Result := GNextTapId;
    Inc(GNextTapId);
    if GNextTapId <= 0 then GNextTapId := 1;
    N := Length(GTaps);
    SetLength(GTaps, N + 1);
    GTaps[N].Id := Result;
    GTaps[N].Notify := Notify;
    DiagnosticDedupInit(GTaps[N].Dedup);
  finally
    GDiagLock.Release;
  end;
end;

procedure ReleaseDiagnosticTap(TapId: Integer);
var
  I, J: Integer;
begin
  if not GHookInit then Exit;
  GDiagLock.Acquire;
  try
    for I := 0 to High(GTaps) do
      if GTaps[I].Id = TapId then
      begin
        DiagnosticDedupDone(GTaps[I].Dedup);
        for J := I to High(GTaps) - 1 do
          GTaps[J] := GTaps[J + 1];
        SetLength(GTaps, Length(GTaps) - 1);
        Break;
      end;
  finally
    GDiagLock.Release;
  end;
end;

function EmitProbeHookDeliveries: Integer;
begin
  GNotifyCount := 0;
  SetDiagnosticHook(@CountingHook);
  EmitDiagnostic(dcGpuNoAdapter, '', '   ', 'gpu_no_adapter');
  Result := GNotifyCount;
  ClearDiagnosticHook;
end;

function EmitProbeTapDeliveries: Integer;
var
  TapId: Integer;
begin
  GNotifyCount := 0;
  ClearDiagnosticHook;
  TapId := TapDiagnostics(@CountingHook);
  EmitDiagnostic(dcGpuNoAdapter, '', 'probe', 'gpu_no_adapter');
  Result := GNotifyCount;
  ReleaseDiagnosticTap(TapId);
end;

function DiagnosticSeverityAsStr(S: TDiagnosticSeverity): string;
begin
  case S of
    dsDegraded: Result := 'degraded';
    dsError: Result := 'error';
    dsFatal: Result := 'fatal';
  end;
end;

function DiagnosticSubsystemAsStr(S: TDiagnosticSubsystem): string;
begin
  case S of
    dssGpu: Result := 'gpu';
    dssSurface: Result := 'surface';
    dssShader: Result := 'shader';
    dssOverlay: Result := 'overlay';
    dssImage: Result := 'image';
  end;
end;

function DiagnosticCodeAsStr(C: TDiagnosticCode): string;
begin
  case C of
    dcGpuBackendFeatureMissing: Result := 'gpu_backend_feature_missing';
    dcGpuBackendUnavailable: Result := 'gpu_backend_unavailable';
    dcGpuBackendOsUnsupported: Result := 'gpu_backend_os_unsupported';
    dcGpuBackendFeatureFallback: Result := 'gpu_backend_feature_fallback';
    dcGpuNoAdapter: Result := 'gpu_no_adapter';
    dcGpuAdapterFallback: Result := 'gpu_adapter_fallback';
    dcGpuDirectVulkanFallback: Result := 'gpu_direct_vulkan_fallback';
    dcGpuDeviceLost: Result := 'gpu_device_lost';
    dcGpuUncapturedError: Result := 'gpu_uncaptured_error';
    dcGpuSoftwareFallback: Result := 'gpu_software_fallback';
    dcGpuSurfaceReplaceRetry: Result := 'gpu_surface_replace_retry';
    dcGpuSurfaceGiveUp: Result := 'gpu_surface_give_up';
    dcDiagnosticsMuted: Result := 'diagnostics_muted';
  end;
end;

function DiagnosticCodeIsDiscrete(C: TDiagnosticCode): Boolean;
begin
  Result := C = dcGpuDeviceLost;
end;

function IsUtf8Boundary(const S: RawByteString; ByteIdx: Integer): Boolean;
var
  B: Byte;
begin
  if ByteIdx <= 0 then Exit(True);
  if ByteIdx > Length(S) then Exit(True);
  B := Byte(S[ByteIdx]);
  Result := (B and $C0) <> $80;
end;

function TruncateToBytes(const Text: string; MaxBytes: Integer): string;
const
  Suffix = '...';
var
  Raw: RawByteString;
  EndPos: Integer;
begin
  Raw := UTF8Encode(Text);
  if Length(Raw) <= MaxBytes then
    Exit(UTF8ToString(Raw));
  if MaxBytes <= Length(UTF8Encode(Suffix)) then
  begin
    EndPos := MaxBytes;
    while (EndPos > 0) and not IsUtf8Boundary(Raw, EndPos) do
      Dec(EndPos);
    Exit(UTF8ToString(Copy(Raw, 1, EndPos)));
  end;
  EndPos := MaxBytes - Length(UTF8Encode(Suffix));
  while (EndPos > 0) and not IsUtf8Boundary(Raw, EndPos + 1) do
    Dec(EndPos);
  Result := UTF8ToString(Copy(Raw, 1, EndPos)) + Suffix;
end;

function TruncateMessage(const Message, Fallback: string): string;
var
  Trimmed, Fb: string;
begin
  Trimmed := Trim(Message);
  if Trimmed = '' then
  begin
    Fb := Trim(Fallback);
    Exit(TruncateToBytes(Fb, MAX_DIAGNOSTIC_MESSAGE_BYTES));
  end;
  Result := TruncateToBytes(Trimmed, MAX_DIAGNOSTIC_MESSAGE_BYTES);
end;

function FindBucketIndex(var D: TDiagnosticDedup; Code: TDiagnosticCode): Integer;
var
  I: Integer;
begin
  for I := 0 to High(D.Buckets) do
    if D.Buckets[I].Code = Code then
      Exit(I);
  Result := -1;
end;

function EnsureBucket(var D: TDiagnosticDedup; Code: TDiagnosticCode): Integer;
var
  Idx: Integer;
begin
  Idx := FindBucketIndex(D, Code);
  if Idx >= 0 then Exit(Idx);
  Idx := Length(D.Buckets);
  SetLength(D.Buckets, Idx + 1);
  D.Buckets[Idx].Code := Code;
  D.Buckets[Idx].SeenWindow := TStringList.Create;
  D.Buckets[Idx].SeenMessage := TStringList.Create;
  D.Buckets[Idx].Delivered := 0;
  D.Buckets[Idx].Silenced := False;
  Result := Idx;
end;

procedure DiagnosticDedupInit(out D: TDiagnosticDedup);
begin
  SetLength(D.Buckets, 0);
end;

procedure DiagnosticDedupDone(var D: TDiagnosticDedup);
var
  I: Integer;
begin
  for I := 0 to High(D.Buckets) do
  begin
    D.Buckets[I].SeenWindow.Free;
    D.Buckets[I].SeenMessage.Free;
  end;
  SetLength(D.Buckets, 0);
end;

procedure DiagnosticDedupClearCode(var D: TDiagnosticDedup; Code: TDiagnosticCode);
var
  I, J: Integer;
begin
  I := FindBucketIndex(D, Code);
  if I < 0 then Exit;
  D.Buckets[I].SeenWindow.Free;
  D.Buckets[I].SeenMessage.Free;
  for J := I to High(D.Buckets) - 1 do
    D.Buckets[J] := D.Buckets[J + 1];
  SetLength(D.Buckets, Length(D.Buckets) - 1);
end;

function WindowMatches(const Stored, WindowKey: string): Boolean;
begin
  if Stored = '' then
    Result := WindowKey = ''
  else
    Result := Stored = WindowKey;
end;

function DiagnosticDedupCheck(var D: TDiagnosticDedup; Code: TDiagnosticCode;
  const WindowKey, Message: string): TDedupDecision;
var
  I, B: Integer;
  WNorm: string;
begin
  WNorm := Trim(WindowKey);
  B := EnsureBucket(D, Code);
  if D.Buckets[B].Silenced then
    Exit(ddSuppress);
  if DiagnosticCodeIsDiscrete(Code) then
  begin
    if D.Buckets[B].Delivered < MAX_DISTINCT_PER_CODE then
    begin
      Inc(D.Buckets[B].Delivered);
      Exit(ddEmit);
    end;
    D.Buckets[B].Silenced := True;
    Exit(ddMute);
  end;
  for I := 0 to D.Buckets[B].SeenWindow.Count - 1 do
    if WindowMatches(D.Buckets[B].SeenWindow[I], WNorm) and
      (D.Buckets[B].SeenMessage[I] = Message) then
      Exit(ddSuppress);
  if D.Buckets[B].SeenWindow.Count < MAX_DISTINCT_PER_CODE then
  begin
    D.Buckets[B].SeenWindow.Add(WNorm);
    D.Buckets[B].SeenMessage.Add(Message);
    Exit(ddEmit);
  end;
  D.Buckets[B].Silenced := True;
  Result := ddMute;
end;

end.