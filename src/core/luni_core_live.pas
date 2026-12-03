unit luni_core_live;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/live.rs and crates/rune-core/src/growth.rs for Luni.
  Provides latest-wins TLiveFloat reactive values (smoothing without rebuilding view
  trees), TweenLinearScalar interpolation, and C^2-capped streaming TGrowTrack curves.
  Zero Lazarus LCL dependencies. }

interface

uses
  SysUtils, Math;

const
  GROWTH_START_CAP: Single = 112.5;   { 1.875 * 60 }
  GROWTH_RAMP_PER_S: Single = 28.2;   { ln(1.6) * 60 }
  GROWTH_MAX_CAP: Single = 690.0;     { 11.5 * 60 }
  GROWTH_SUBSTEP_DT: Double = 1.0 / 240.0;

type
  TLiveFloat = record
    Value: Single;
    Target: Single;
    Velocity: Single;
    SmoothTime: Single;
    Version: QWord;
    Dirty: Boolean;
  end;

  TGrowTrack = record
    Height: Single;
    Target: Single;
    Velocity: Single;
    Settled: Boolean;
  end;

function LiveFloatNew(InitialVal: Single; SmoothSec: Single = 0.0): TLiveFloat;
procedure LiveFloatSet(var L: TLiveFloat; NewVal: Single);
procedure LiveFloatSnap(var L: TLiveFloat; NewVal: Single);
function LiveFloatStep(var L: TLiveFloat; Dt: Double): Boolean;
function LiveFloatGet(const L: TLiveFloat): Single;

function TweenLinearScalar(FromVal, ToVal: Single; ElapsedSec, DurationSec: Double): Single;

function GrowTrackNew(InitialHeight: Single): TGrowTrack;
procedure GrowTrackRetarget(var G: TGrowTrack; NewTarget: Single);
function GrowTrackStep(var G: TGrowTrack; Dt: Double; DurationSec: Single = 0.32): Boolean;

implementation

function SanitizeScalar(X: Single): Single; inline;
begin
  if IsNan(X) then Exit(0.0);
  if IsInfinite(X) then
  begin
    if X < 0.0 then Exit(-1e30) else Exit(1e30);
  end;
  if X = 0.0 then Result := 0.0 else Result := X;
end;

function LiveFloatNew(InitialVal: Single; SmoothSec: Single): TLiveFloat;
var
  V: Single;
begin
  V := SanitizeScalar(InitialVal);
  Result.Value := V;
  Result.Target := V;
  Result.Velocity := 0.0;
  Result.SmoothTime := Max(0.0, SmoothSec);
  Result.Version := 0;
  Result.Dirty := False;
end;

procedure LiveFloatSet(var L: TLiveFloat; NewVal: Single);
var
  V: Single;
begin
  V := SanitizeScalar(NewVal);
  if Abs(L.Target - V) <= 1e-7 then Exit;
  L.Target := V;
  Inc(L.Version);
  if L.SmoothTime <= 1e-5 then
  begin
    L.Value := V;
    L.Velocity := 0.0;
    L.Dirty := False;
  end
  else
    L.Dirty := True;
end;

procedure LiveFloatSnap(var L: TLiveFloat; NewVal: Single);
var
  V: Single;
begin
  V := SanitizeScalar(NewVal);
  L.Value := V;
  L.Target := V;
  L.Velocity := 0.0;
  Inc(L.Version);
  L.Dirty := False;
end;

function LiveFloatStep(var L: TLiveFloat; Dt: Double): Boolean;
var
  Omega, X, ExpT, Change, Temp, NewVal: Double;
begin
  if (Abs(L.Value - L.Target) <= 1e-4) and (Abs(L.Velocity) <= 1e-3) then
  begin
    L.Value := L.Target;
    L.Velocity := 0.0;
    L.Dirty := False;
    Exit(False);
  end;
  if (L.SmoothTime <= 1e-5) or (Dt <= 0.0) then
  begin
    L.Value := L.Target;
    L.Velocity := 0.0;
    L.Dirty := False;
    Exit(True);
  end;

  { Critically damped exponential smoothing (mirrors Game Programming Gems 4 SmoothDamp) }
  Omega := 2.0 / Max(0.001, Double(L.SmoothTime));
  X := Omega * Dt;
  ExpT := 1.0 / (1.0 + X + 0.48 * X * X + 0.235 * X * X * X);
  Change := Double(L.Value) - Double(L.Target);
  Temp := (Double(L.Velocity) + Omega * Change) * Dt;
  L.Velocity := (Double(L.Velocity) - Omega * Temp) * ExpT;
  NewVal := Double(L.Target) + (Change + Temp) * ExpT;

  if (Double(L.Target) - Double(L.Value) > 0.0) = (NewVal > Double(L.Target)) then
  begin
    NewVal := L.Target;
    L.Velocity := 0.0;
  end;
  L.Value := NewVal;
  L.Dirty := Abs(L.Value - L.Target) > 1e-4;
  Result := L.Dirty or (Abs(L.Velocity) > 1e-3);
end;

function LiveFloatGet(const L: TLiveFloat): Single;
begin
  Result := L.Value;
end;

function TweenLinearScalar(FromVal, ToVal: Single; ElapsedSec, DurationSec: Double): Single;
var
  T: Double;
begin
  if DurationSec <= 0.0 then Exit(ToVal);
  T := ElapsedSec / DurationSec;
  if T <= 0.0 then Exit(FromVal);
  if T >= 1.0 then Exit(ToVal);
  Result := Double(FromVal) * (1.0 - T) + Double(ToVal) * T;
end;

function GrowTrackNew(InitialHeight: Single): TGrowTrack;
var
  H: Single;
begin
  H := Max(0.0, SanitizeScalar(InitialHeight));
  Result.Height := H;
  Result.Target := H;
  Result.Velocity := 0.0;
  Result.Settled := True;
end;

procedure GrowTrackRetarget(var G: TGrowTrack; NewTarget: Single);
var
  T: Single;
begin
  T := Max(0.0, SanitizeScalar(NewTarget));
  G.Target := T;
  if (Abs(G.Height - G.Target) > 0.05) or (Abs(G.Velocity) > 0.5) then
    G.Settled := False;
end;

function GrowTrackStep(var G: TGrowTrack; Dt: Double; DurationSec: Single): Boolean;
var
  Rem, SubDt, Omega, Force, MaxV: Double;
begin
  if Dt <= 0.0 then Exit(not G.Settled);
  Rem := Min(0.25, Dt);
  Omega := 2.0 / Max(0.05, Double(DurationSec));
  while Rem > 1e-6 do
  begin
    SubDt := Min(Rem, GROWTH_SUBSTEP_DT);
    Force := Omega * Omega * (Double(G.Target) - Double(G.Height)) - 2.0 * Omega * Double(G.Velocity);
    G.Velocity := G.Velocity + Force * SubDt;
    MaxV := GROWTH_MAX_CAP;
    if G.Velocity > MaxV then G.Velocity := MaxV
    else if G.Velocity < -MaxV then G.Velocity := -MaxV;
    G.Height := Max(0.0, G.Height + G.Velocity * SubDt);
    Rem := Rem - SubDt;
  end;
  if (Abs(G.Height - G.Target) <= 0.05) and (Abs(G.Velocity) <= 0.5) then
  begin
    G.Height := G.Target;
    G.Velocity := 0.0;
    G.Settled := True;
  end
  else
    G.Settled := False;
  Result := not G.Settled;
end;

end.
