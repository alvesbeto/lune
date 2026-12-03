unit luni_media;

{$mode objfpc}{$H+}

{ Dynamic audio/media probe (PipeWire / PulseAudio) and PCM frame helper for Luni
  (ported from crates/rune-media architecture). Zero LCL dependencies. }

interface

uses
  SysUtils, Math, dynlibs;

type
  TAudioBackendKind = (abNone, abPipeWire, abPulseAudio);

  TPcmToneSpec = record
    SampleRate: LongWord;
    Channels: Word;
    FreqHz: Single;
    DurationSec: Single;
    Gain: Single;
  end;

  TSingleArray = array of Single;

  TLuniAudioDevice = class
  private
    FBackend: TAudioBackendKind;
    FLibHandle: TLibHandle;
    FBackendVersion: string;
  public
    constructor Create;
    destructor Destroy; override;
    function Ready: Boolean;
    property Backend: TAudioBackendKind read FBackend;
    property BackendVersion: string read FBackendVersion;
  end;

function SynthesizeSinePcm(const Spec: TPcmToneSpec): TSingleArray;

implementation

constructor TLuniAudioDevice.Create;
type
  TPwGetVerFn = function: PAnsiChar; cdecl;
  TPaGetVerFn = function: PAnsiChar; cdecl;
var
  VerFn: Pointer;
begin
  inherited Create;
  FBackend := abNone;
  FLibHandle := NilHandle;
  FBackendVersion := '';

  FLibHandle := LoadLibrary('libpipewire-0.3.so.0');
  if FLibHandle <> NilHandle then
  begin
    FBackend := abPipeWire;
    VerFn := GetProcedureAddress(FLibHandle, 'pw_get_library_version');
    if VerFn <> nil then
      FBackendVersion := string(TPwGetVerFn(VerFn)());
    Exit;
  end;

  FLibHandle := LoadLibrary('libpulse.so.0');
  if FLibHandle <> NilHandle then
  begin
    FBackend := abPulseAudio;
    VerFn := GetProcedureAddress(FLibHandle, 'pa_get_library_version');
    if VerFn <> nil then
      FBackendVersion := string(TPaGetVerFn(VerFn)());
  end;
end;

destructor TLuniAudioDevice.Destroy;
begin
  if FLibHandle <> NilHandle then
  begin
    UnloadLibrary(FLibHandle);
    FLibHandle := NilHandle;
  end;
  inherited Destroy;
end;

function TLuniAudioDevice.Ready: Boolean;
begin
  Result := FBackend <> abNone;
end;

function SynthesizeSinePcm(const Spec: TPcmToneSpec): TSingleArray;
var
  Frames, I, Ch, OutIdx: LongWord;
  Val: Single;
begin
  if (Spec.SampleRate = 0) or (Spec.Channels = 0) or (Spec.DurationSec <= 0.0) then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  Frames := Round(Spec.SampleRate * Spec.DurationSec);
  SetLength(Result, Frames * Spec.Channels);
  OutIdx := 0;
  for I := 0 to Frames - 1 do
  begin
    Val := Sin(2.0 * Pi * Spec.FreqHz * (I / Spec.SampleRate)) * Spec.Gain;
    for Ch := 0 to Spec.Channels - 1 do
    begin
      Result[OutIdx] := Val;
      Inc(OutIdx);
    end;
  end;
end;

end.
