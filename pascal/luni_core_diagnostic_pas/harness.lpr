program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function SeverityFromName(const S: string): TDiagnosticSeverity;
begin
  if S = 'degraded' then Exit(dsDegraded);
  if S = 'error' then Exit(dsError);
  if S = 'fatal' then Exit(dsFatal);
  Halt(1);
end;

function SubsystemFromName(const S: string): TDiagnosticSubsystem;
begin
  if S = 'gpu' then Exit(dssGpu);
  if S = 'surface' then Exit(dssSurface);
  if S = 'shader' then Exit(dssShader);
  if S = 'overlay' then Exit(dssOverlay);
  if S = 'image' then Exit(dssImage);
  Halt(1);
end;

function CodeFromName(const S: string): TDiagnosticCode;
begin
  if S = 'gpu_backend_feature_missing' then Exit(dcGpuBackendFeatureMissing);
  if S = 'gpu_backend_unavailable' then Exit(dcGpuBackendUnavailable);
  if S = 'gpu_backend_os_unsupported' then Exit(dcGpuBackendOsUnsupported);
  if S = 'gpu_backend_feature_fallback' then Exit(dcGpuBackendFeatureFallback);
  if S = 'gpu_no_adapter' then Exit(dcGpuNoAdapter);
  if S = 'gpu_adapter_fallback' then Exit(dcGpuAdapterFallback);
  if S = 'gpu_direct_vulkan_fallback' then Exit(dcGpuDirectVulkanFallback);
  if S = 'gpu_device_lost' then Exit(dcGpuDeviceLost);
  if S = 'gpu_uncaptured_error' then Exit(dcGpuUncapturedError);
  if S = 'gpu_software_fallback' then Exit(dcGpuSoftwareFallback);
  if S = 'gpu_surface_replace_retry' then Exit(dcGpuSurfaceReplaceRetry);
  if S = 'gpu_surface_give_up' then Exit(dcGpuSurfaceGiveUp);
  if S = 'diagnostics_muted' then Exit(dcDiagnosticsMuted);
  Halt(1);
end;

function DecisionName(D: TDedupDecision): string;
begin
  case D of
    ddEmit: Result := 'emit';
    ddMute: Result := 'mute';
    ddSuppress: Result := 'suppress';
  end;
end;

function CountDeliveries(var D: TDiagnosticDedup; Code: TDiagnosticCode;
  const WindowKey, Message: string): TDedupDecision;
begin
  Result := DiagnosticDedupCheck(D, Code, WindowKey, Message);
end;

function RunDedupBoundedProbe: Integer;
var
  D: TDiagnosticDedup;
  Dec: TDedupDecision;
  I, Delivered: Integer;
begin
  DiagnosticDedupInit(D);
  try
    Delivered := 0;
    Dec := CountDeliveries(D, dcGpuSurfaceReplaceRetry, 'w1', 'dup-msg');
    if Dec <> ddEmit then Halt(1);
    Inc(Delivered);
    Dec := CountDeliveries(D, dcGpuSurfaceReplaceRetry, 'w1', 'dup-msg');
    if Dec <> ddSuppress then Halt(1);
    Dec := CountDeliveries(D, dcGpuSurfaceReplaceRetry, 'w2', 'dup-msg');
    if Dec <> ddEmit then Halt(1);
    Inc(Delivered);
    for I := 2 to MAX_DISTINCT_PER_CODE - 1 do
    begin
      Dec := CountDeliveries(D, dcGpuSurfaceReplaceRetry, 'w1',
        Format('distinct-%d', [I]));
      if Dec <> ddEmit then Halt(1);
      Inc(Delivered);
    end;
  for I := 0 to 5 do
    begin
      Dec := CountDeliveries(D, dcGpuSurfaceReplaceRetry, 'w1',
        Format('overflow-%d', [I]));
      if I = 0 then
      begin
        if Dec <> ddMute then Halt(1);
        Inc(Delivered);
      end
      else if Dec <> ddSuppress then
        Halt(1);
    end;
    Result := Delivered;
  finally
    DiagnosticDedupDone(D);
  end;
end;

function RunDedupOtherCodeAfterMute: string;
var
  D: TDiagnosticDedup;
  Dec: TDedupDecision;
  I: Integer;
begin
  DiagnosticDedupInit(D);
  try
    for I := 0 to MAX_DISTINCT_PER_CODE do
      DiagnosticDedupCheck(D, dcGpuSurfaceReplaceRetry, 'w1', Format('m-%d', [I]));
    Dec := DiagnosticDedupCheck(D, dcGpuSoftwareFallback, 'w1', 'switched to software');
    Result := DecisionName(Dec);
  finally
    DiagnosticDedupDone(D);
  end;
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName, Tag: string;
  Data: TJSONData;
  Obj, OutObj, ResObj: TJSONObject;
  Args: TJSONArray;
  Exact, Over, Multi: string;
  Codes: array[0..12] of TDiagnosticCode;
  Names: TStringList;
  J: Integer;
begin
  Codes[0] := dcGpuBackendFeatureMissing;
  Codes[1] := dcGpuBackendUnavailable;
  Codes[2] := dcGpuBackendOsUnsupported;
  Codes[3] := dcGpuBackendFeatureFallback;
  Codes[4] := dcGpuNoAdapter;
  Codes[5] := dcGpuAdapterFallback;
  Codes[6] := dcGpuDirectVulkanFallback;
  Codes[7] := dcGpuDeviceLost;
  Codes[8] := dcGpuUncapturedError;
  Codes[9] := dcGpuSoftwareFallback;
  Codes[10] := dcGpuSurfaceReplaceRetry;
  Codes[11] := dcGpuSurfaceGiveUp;
  Codes[12] := dcDiagnosticsMuted;

  if ParamCount < 1 then Halt(2);
  SL := TStringList.Create;
  try
    SL.LoadFromFile(ParamStr(1));
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line = '' then Continue;
      Data := GetJSON(Line);
      try
        Obj := TJSONObject(Data);
        FnName := Obj.Strings['fn'];
        Args := Obj.Arrays['args'];
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'severity_as_str' then
            OutObj.Add('ok', DiagnosticSeverityAsStr(SeverityFromName(Args.Strings[0])))
          else if FnName = 'subsystem_as_str' then
            OutObj.Add('ok', DiagnosticSubsystemAsStr(SubsystemFromName(Args.Strings[0])))
          else if FnName = 'code_as_str' then
            OutObj.Add('ok', DiagnosticCodeAsStr(CodeFromName(Args.Strings[0])))
          else if FnName = 'code_as_str_unique_count' then
          begin
            Names := TStringList.Create;
            try
              Names.Sorted := True;
              Names.Duplicates := dupIgnore;
              for J := 0 to High(Codes) do
                Names.Add(DiagnosticCodeAsStr(Codes[J]));
              OutObj.Add('ok', Names.Count);
            finally
              Names.Free;
            end;
          end
          else if FnName = 'truncate_message' then
            OutObj.Add('ok', TruncateMessage(Args.Strings[0], Args.Strings[1]))
          else if FnName = 'truncate_message_len' then
          begin
            Tag := Args.Strings[0];
            if Tag = 'exact512' then
            begin
              Exact := StringOfChar('a', MAX_DIAGNOSTIC_MESSAGE_BYTES);
              OutObj.Add('ok', Length(UTF8Encode(TruncateMessage(Exact, 'fallback'))));
            end
            else if Tag = 'ascii_over' then
            begin
              Over := StringOfChar('x', MAX_DIAGNOSTIC_MESSAGE_BYTES + 100);
              OutObj.Add('ok', Length(UTF8Encode(TruncateMessage(Over, 'fallback'))));
            end
            else
              Halt(1);
          end
          else if FnName = 'truncate_message_flag' then
          begin
            Multi := StringOfChar('b', MAX_DIAGNOSTIC_MESSAGE_BYTES - 5) + #$F0#$9F#$A6#$80#$F0#$9F#$A6#$80;
            ResObj := TJSONObject.Create;
            ResObj.Add('max_len', Length(UTF8Encode(TruncateMessage(Multi, 'fallback'))));
            ResObj.Add('ends_ellipsis',
              Copy(TruncateMessage(Multi, 'fallback'), Length(TruncateMessage(Multi, 'fallback')) - 2, 3) = '...');
            OutObj.Add('ok', ResObj);
          end
          else if FnName = 'dedup_bounded_mute_probe' then
            OutObj.Add('ok', RunDedupBoundedProbe)
          else if FnName = 'dedup_other_code_after_mute' then
            OutObj.Add('ok', RunDedupOtherCodeAfterMute)
          else if FnName = 'emit_probe_hook' then
            OutObj.Add('ok', EmitProbeHookDeliveries)
          else if FnName = 'emit_no_hook' then
          begin
            ClearDiagnosticHook;
            EmitDiagnostic(dcGpuNoAdapter, '', 'x', 'gpu_no_adapter');
            OutObj.Add('ok', 0);
          end
          else if FnName = 'emit_probe_tap' then
            OutObj.Add('ok', EmitProbeTapDeliveries)
          else
            Halt(1);
          WriteLn(OutObj.AsJSON);
        finally
          OutObj.Free;
        end;
      finally
        Data.Free;
      end;
    end;
  finally
    SL.Free;
  end;
end.