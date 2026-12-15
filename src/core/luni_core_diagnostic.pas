unit luni_core_diagnostic;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/diagnostic.rs — structured runtime diagnostics API
  (enums, truncation, bounded per-code dedup). Global emit/tap wiring lands in GPU/runtime. }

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
  TLuniDiagnostic = record
    Subsystem: TDiagnosticSubsystem;
    Severity: TDiagnosticSeverity;
    Code: TDiagnosticCode;
    Message: string;
    WindowKey: string;
  end;

  TDiagnosticNotify = procedure(const D: TLuniDiagnostic);

procedure OnDiagnostic(Notify: TDiagnosticNotify);
procedure ClearDiagnosticHook;
function TapDiagnostics(Notify: TDiagnosticNotify): Integer;
procedure ReleaseDiagnosticTap(TapId: Integer);
procedure ResetDiagnosticCode(Code: TDiagnosticCode);
function HasDiagnosticListeners: Boolean;
procedure EmitDiagnostic(Subsystem: TDiagnosticSubsystem; Severity: TDiagnosticSeverity;
  Code: TDiagnosticCode; const WindowKey, Message, Fallback: string);

implementation

type
  TTapEntry = record
    Id: Integer;
    Notify: TDiagnosticNotify;
    Dedup: TDiagnosticDedup;
  end;

var
  GHookNotify: TDiagnosticNotify;
  GHookDedup: TDiagnosticDedup;
  GTaps: array of TTapEntry;
  GNextTapId: Integer;
  GDiagLock: TCriticalSection;
  GInDispatch: Boolean;
  GDiagReady: Boolean;

procedure EnsureDiagRegistry;
begin
  if GDiagReady then Exit;
  GDiagLock := TCriticalSection.Create;
  DiagnosticDedupInit(GHookDedup);
  SetLength(GTaps, 0);
  GNextTapId := 1;
  GDiagReady := True;
end;

procedure SyncListenerCount;
begin
  { Hook + taps only; fast path in EmitDiagnostic. }
end;

function HasDiagnosticListeners: Boolean;
begin
  if not GDiagReady then Exit(False);
  Result := (GHookNotify <> nil) or (Length(GTaps) > 0);
end;

procedure OnDiagnostic(Notify: TDiagnosticNotify);
begin
  EnsureDiagRegistry;
  GDiagLock.Acquire;
  try
    DiagnosticDedupDone(GHookDedup);
    DiagnosticDedupInit(GHookDedup);
    GHookNotify := Notify;
  finally
    GDiagLock.Release;
  end;
end;

procedure ClearDiagnosticHook;
begin
  if not GDiagReady then Exit;
  GDiagLock.Acquire;
  try
    GHookNotify := nil;
    DiagnosticDedupDone(GHookDedup);
    DiagnosticDedupInit(GHookDedup);
  finally
    GDiagLock.Release;
  end;
end;

function TapDiagnostics(Notify: TDiagnosticNotify): Integer;
var
  N: Integer;
begin
  EnsureDiagRegistry;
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
  if not GDiagReady then Exit;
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

procedure ResetDiagnosticCode(Code: TDiagnosticCode);
var
  I: Integer;
begin
  if not GDiagReady then Exit;
  GDiagLock.Acquire;
  try
    DiagnosticDedupClearCode(GHookDedup, Code);
    for I := 0 to High(GTaps) do
      DiagnosticDedupClearCode(GTaps[I].Dedup, Code);
  finally
    GDiagLock.Release;
  end;
end;

procedure DispatchToNotify(Notify: TDiagnosticNotify; const D: TLuniDiagnostic);
begin
  if Assigned(Notify) then
    Notify(D);
end;

procedure DeliverFromDedup(Notify: TDiagnosticNotify; var Dedup: TDiagnosticDedup;
  const Base: TLuniDiagnostic);
var
  Dec: TDedupDecision;
  Muted: TLuniDiagnostic;
  Msg: string;
begin
  Dec := DiagnosticDedupCheck(Dedup, Base.Code, Base.WindowKey, Base.Message);
  if Dec = ddSuppress then Exit;
  if Dec = ddEmit then
  begin
    DispatchToNotify(Notify, Base);
    Exit;
  end;
  if DiagnosticCodeIsDiscrete(Base.Code) then
    Msg := Format('%d `%s` diagnostics emitted; further diagnostics for this code are muted',
      [MAX_DISTINCT_PER_CODE, DiagnosticCodeAsStr(Base.Code)])
  else
    Msg := Format('%d distinct `%s` diagnostics emitted; further diagnostics for this code are muted',
      [MAX_DISTINCT_PER_CODE, DiagnosticCodeAsStr(Base.Code)]);
  Muted.Subsystem := Base.Subsystem;
  Muted.Severity := dsDegraded;
  Muted.Code := dcDiagnosticsMuted;
  Muted.Message := TruncateToBytes(Msg, MAX_DIAGNOSTIC_MESSAGE_BYTES);
  Muted.WindowKey := '';
  DispatchToNotify(Notify, Muted);
end;

procedure EmitDiagnostic(Subsystem: TDiagnosticSubsystem; Severity: TDiagnosticSeverity;
  Code: TDiagnosticCode; const WindowKey, Message, Fallback: string);
var
  Base: TLuniDiagnostic;
  I: Integer;
  W: string;
begin
  EnsureDiagRegistry;
  if (GHookNotify = nil) and (Length(GTaps) = 0) then Exit;
  if GInDispatch then Exit;
  W := Trim(WindowKey);
  if W = '' then W := '';
  Base.Subsystem := Subsystem;
  Base.Severity := Severity;
  Base.Code := Code;
  Base.Message := TruncateMessage(Message, Fallback);
  if W <> '' then
    Base.WindowKey := TruncateToBytes(W, MAX_DIAGNOSTIC_MESSAGE_BYTES)
  else
    Base.WindowKey := '';
  GInDispatch := True;
  try
    GDiagLock.Acquire;
    try
      if GHookNotify <> nil then
        DeliverFromDedup(GHookNotify, GHookDedup, Base);
      for I := 0 to High(GTaps) do
        if GTaps[I].Notify <> nil then
          DeliverFromDedup(GTaps[I].Notify, GTaps[I].Dedup, Base);
    finally
      GDiagLock.Release;
    end;
  finally
    GInDispatch := False;
  end;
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

finalization
  if GDiagReady then
  begin
    ClearDiagnosticHook;
    while Length(GTaps) > 0 do
      ReleaseDiagnosticTap(GTaps[High(GTaps)].Id);
    DiagnosticDedupDone(GHookDedup);
    GDiagLock.Free;
    GDiagReady := False;
  end;

end.