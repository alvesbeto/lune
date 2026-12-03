unit luni_motion_spring;

{$mode objfpc}{$H+}

{ Port of crates/rune-motion/src/spring.rs and closed-form spring math from layer.rs for Luni.
  Springs parameterised by perceptual duration and bounce (SwiftUI Spring(duration:bounce:)). }

interface

uses
  Math;

const
  TAU: Single = 2.0 * Pi;
  MAX_SETTLE: Double = 120.0;

type
  TSpring = record
    Duration: Single;
    Bounce: Single;
  end;

  TSpringPair = record
    Enter: TSpring;
    ExitSpring: TSpring;
  end;

  TSpringEps = record
    Pos: Single;
    Vel: Single;
  end;

  TSpringRegime = (srRest, srUnder, srCritical, srOver);

  TSpringLayer = record
    T0: Double;
    EndTime: Double;
    C: array[0..5] of Single;
    Regime: TSpringRegime;
  end;

function SpringNew(Duration, Bounce: Single): TSpring;
function SpringFromResponse(Response, DampingFraction: Single): TSpring;
function SpringFromOmegaZeta(Omega, Zeta: Single): TSpring;
function SpringFromStiffnessDamping(Stiffness, Damping, Mass: Single): TSpring;
function SpringFromMotion(VisualDuration, Bounce: Single): TSpring;
function SpringMotionVisualDuration(const S: TSpring): Single;

function SpringOmega(const S: TSpring): Single;
function SpringZeta(const S: TSpring): Single;
function SpringStiffness(const S: TSpring): Single;
function SpringDamping(const S: TSpring): Single;
function SpringWithDuration(const S: TSpring; Duration: Single): TSpring;

function SpringNone: TSpring;
function SpringSmooth: TSpring;
function SpringSnappy: TSpring;
function SpringBouncy: TSpring;
function SpringDefault: TSpring;
function SpringInteractive: TSpring;

function SpringLayerUnbounded(const S: TSpring; T0: Double; Offset, V0: Single): TSpringLayer;
function SpringLayer(const S: TSpring; T0: Double; Offset, V0: Single; const Eps: TSpringEps): TSpringLayer;
procedure SpringLayerSample(const Layer: TSpringLayer; Now: Double; out Offset, Velocity: Single);

procedure SpringSample(const S: TSpring; X0, V0, Target, T: Single; out Pos, Vel: Single);
function SpringSettlingDuration(const S: TSpring; Epsilon: Single): Single;
function SpringSettlingDurationFrom(const S: TSpring; FromVal, Velocity, Target, Epsilon: Single): Single;

function SpringPairNew(const Enter, ExitS: TSpring): TSpringPair;
function SpringPairWithExitRatio(const Enter: TSpring; Ratio: Single): TSpringPair;

implementation

function SpringNew(Duration, Bounce: Single): TSpring;
begin
  Assert((Duration > 0.0) and (Duration < 1e4), 'spring duration must be positive seconds');
  Assert((Bounce > -1.0) and (Bounce < 1.0), 'spring bounce must be in (-1, 1)');
  Result.Duration := Duration;
  Result.Bounce := Bounce;
end;

function SpringFromOmegaZeta(Omega, Zeta: Single): TSpring;
var
  Bounce: Single;
begin
  Assert((Omega > 0.0) and (Zeta > 0.0), 'omega and zeta must be positive');
  if Zeta <= 1.0 then
    Bounce := 1.0 - Zeta
  else
    Bounce := 1.0 / Zeta - 1.0;
  if Bounce < -0.999 then Bounce := -0.999
  else if Bounce > 0.999 then Bounce := 0.999;
  Result := SpringNew(TAU / Omega, Bounce);
end;

function SpringFromResponse(Response, DampingFraction: Single): TSpring;
begin
  Result := SpringFromOmegaZeta(TAU / Response, DampingFraction);
end;

function SpringFromStiffnessDamping(Stiffness, Damping, Mass: Single): TSpring;
var
  Omega, Zeta: Single;
begin
  Omega := Sqrt(Stiffness / Mass);
  Zeta := Damping / (2.0 * Sqrt(Stiffness * Mass));
  Result := SpringFromOmegaZeta(Omega, Zeta);
end;

function SpringFromMotion(VisualDuration, Bounce: Single): TSpring;
begin
  Result := SpringNew(VisualDuration * 1.2, Bounce);
end;

function SpringMotionVisualDuration(const S: TSpring): Single;
begin
  Result := S.Duration / 1.2;
end;

function SpringOmega(const S: TSpring): Single;
begin
  Result := TAU / S.Duration;
end;

function SpringZeta(const S: TSpring): Single;
begin
  if S.Bounce >= 0.0 then
    Result := 1.0 - S.Bounce
  else
    Result := 1.0 / (1.0 + S.Bounce);
end;

function SpringStiffness(const S: TSpring): Single;
var
  W: Single;
begin
  W := SpringOmega(S);
  Result := W * W;
end;

function SpringDamping(const S: TSpring): Single;
begin
  Result := 2.0 * SpringZeta(S) * SpringOmega(S);
end;

function SpringWithDuration(const S: TSpring; Duration: Single): TSpring;
begin
  Result := SpringNew(Duration, S.Bounce);
end;

function SpringNone: TSpring; begin Result := SpringNew(1e-6, 0.0); end;
function SpringSmooth: TSpring; begin Result := SpringNew(0.5, 0.0); end;
function SpringSnappy: TSpring; begin Result := SpringNew(0.5, 0.15); end;
function SpringBouncy: TSpring; begin Result := SpringNew(0.5, 0.3); end;
function SpringDefault: TSpring; begin Result := SpringNew(0.5, 0.0); end;
function SpringInteractive: TSpring; begin Result := SpringFromResponse(0.15, 0.86); end;

function SpringLayerUnbounded(const S: TSpring; T0: Double; Offset, V0: Single): TSpringLayer;
var
  Omega, Zeta, A, B, Sigma, Wd, Root, R1, R2, C1: Single;
begin
  Result := Default(TSpringLayer);
  if (Offset = 0.0) and (V0 = 0.0) then
  begin
    Result.Regime := srRest;
    Result.EndTime := -Infinity;
    Exit;
  end;
  Omega := SpringOmega(S);
  Zeta := SpringZeta(S);
  A := Offset;
  Result.T0 := T0;
  Result.EndTime := Infinity;
  if Abs(Zeta - 1.0) < 1e-4 then
  begin
    B := V0 + Omega * A;
    Result.Regime := srCritical;
    Result.C[0] := A;
    Result.C[1] := B;
    Result.C[2] := B - Omega * A;
    Result.C[3] := -Omega * B;
    Result.C[4] := Omega;
    Result.C[5] := 0.0;
  end
  else if Zeta < 1.0 then
  begin
    Sigma := Zeta * Omega;
    Wd := Omega * Sqrt(1.0 - Zeta * Zeta);
    B := (V0 + Sigma * A) / Wd;
    Result.Regime := srUnder;
    Result.C[0] := A;
    Result.C[1] := B;
    Result.C[2] := B * Wd - Sigma * A;
    Result.C[3] := -A * Wd - Sigma * B;
    Result.C[4] := Sigma;
    Result.C[5] := Wd;
  end
  else
  begin
    Root := Sqrt(Zeta * Zeta - 1.0);
    R1 := -Omega * (Zeta - Root);
    R2 := -Omega * (Zeta + Root);
    C1 := (V0 - R2 * A) / (R1 - R2);
    Result.Regime := srOver;
    Result.C[0] := C1;
    Result.C[1] := A - C1;
    Result.C[2] := R1;
    Result.C[3] := R2;
    Result.C[4] := 0.0;
    Result.C[5] := 0.0;
  end;
end;

function TailAtCritical(A, B, Omega, T: Double): Double;
var
  Ext: Double;
  function AtT(Tt: Double): Double;
  begin
    Result := Abs((A + B * Tt) * Exp(-Omega * Tt));
  end;
begin
  Result := AtT(T);
  if B = 0.0 then
    Ext := -1.0
  else
    Ext := 1.0 / Omega - A / B;
  if Ext > T then
    Result := Max(Result, AtT(Ext));
end;

function SettleAfter(const Layer: TSpringLayer; const Eps: TSpringEps): Double;
var
  Ep, Ev, Sigma, Tp, Tv, Omega, Lo, Hi, Mid, Scale: Double;
  I: Integer;
  function CriticalOk(T: Double): Boolean;
  begin
    Result := (TailAtCritical(Layer.C[0], Layer.C[1], Omega, T) <= Ep) and
              (TailAtCritical(Layer.C[2], Layer.C[3], Omega, T) <= Ev);
  end;
  function OverOk(T: Double): Boolean;
  var
    Env, Envv, E1, E2: Double;
  begin
    E1 := Exp(Double(Layer.C[2]) * T);
    E2 := Exp(Double(Layer.C[3]) * T);
    Env := Abs(Double(Layer.C[0])) * E1 + Abs(Double(Layer.C[1])) * E2;
    Envv := Abs(Double(Layer.C[0]) * Double(Layer.C[2])) * E1 +
            Abs(Double(Layer.C[1]) * Double(Layer.C[3])) * E2;
    Result := (Env <= Ep) and (Envv <= Ev);
  end;
begin
  Ep := Eps.Pos;
  Ev := Eps.Vel;
  Result := 0.0;
  case Layer.Regime of
    srUnder:
      begin
        Sigma := Layer.C[4];
        Tp := Ln(Hypot(Layer.C[0], Layer.C[1]) / Ep);
        Tv := Ln(Hypot(Layer.C[2], Layer.C[3]) / Ev);
        Result := Max(Tp, Tv) / Sigma;
      end;
    srCritical:
      begin
        Omega := Layer.C[4];
        if CriticalOk(0.0) then Exit(0.0);
        Scale := Max(1.0 / Omega, 1e-3);
        Hi := Scale;
        while not CriticalOk(Hi) do
        begin
          Hi := Hi * 2.0;
          if Hi > MAX_SETTLE then Exit(MAX_SETTLE);
        end;
        Lo := 0.0;
        for I := 0 to 39 do
        begin
          Mid := 0.5 * (Lo + Hi);
          if CriticalOk(Mid) then Hi := Mid else Lo := Mid;
        end;
        Result := Hi;
      end;
    srOver:
      begin
        if OverOk(0.0) then Exit(0.0);
        Scale := Max(-1.0 / Double(Layer.C[2]), 1e-3);
        Hi := Scale;
        while not OverOk(Hi) do
        begin
          Hi := Hi * 2.0;
          if Hi > MAX_SETTLE then Exit(MAX_SETTLE);
        end;
        Lo := 0.0;
        for I := 0 to 39 do
        begin
          Mid := 0.5 * (Lo + Hi);
          if OverOk(Mid) then Hi := Mid else Lo := Mid;
        end;
        Result := Hi;
      end;
    srRest:
      Result := 0.0;
  end;
  if IsNan(Result) or IsInfinite(Result) then
    Result := MAX_SETTLE
  else if Result < 0.0 then
    Result := 0.0
  else if Result > MAX_SETTLE then
    Result := MAX_SETTLE;
end;

function SpringLayer(const S: TSpring; T0: Double; Offset, V0: Single; const Eps: TSpringEps): TSpringLayer;
begin
  Result := SpringLayerUnbounded(S, T0, Offset, V0);
  if Result.Regime <> srRest then
    Result.EndTime := T0 + SettleAfter(Result, Eps);
end;

procedure SpringLayerSample(const Layer: TSpringLayer; Now: Double; out Offset, Velocity: Single);
var
  Tau, E, S, Co, E1, E2: Single;
begin
  if (Layer.Regime = srRest) or (Now >= Layer.EndTime) then
  begin
    Offset := 0.0;
    Velocity := 0.0;
    Exit;
  end;
  if Now > Layer.T0 then
    Tau := Now - Layer.T0
  else
    Tau := 0.0;
  case Layer.Regime of
    srUnder:
      begin
        E := Exp(-Layer.C[4] * Tau);
        SinCos(Layer.C[5] * Tau, S, Co);
        Offset := E * (Layer.C[0] * Co + Layer.C[1] * S);
        Velocity := E * (Layer.C[2] * Co + Layer.C[3] * S);
      end;
    srCritical:
      begin
        E := Exp(-Layer.C[4] * Tau);
        Offset := (Layer.C[0] + Layer.C[1] * Tau) * E;
        Velocity := (Layer.C[2] + Layer.C[3] * Tau) * E;
      end;
    srOver:
      begin
        E1 := Exp(Layer.C[2] * Tau);
        E2 := Exp(Layer.C[3] * Tau);
        Offset := Layer.C[0] * E1 + Layer.C[1] * E2;
        Velocity := Layer.C[0] * Layer.C[2] * E1 + Layer.C[1] * Layer.C[3] * E2;
      end;
    srRest:
      begin
        Offset := 0.0;
        Velocity := 0.0;
      end;
  end;
end;

procedure SpringSample(const S: TSpring; X0, V0, Target, T: Single; out Pos, Vel: Single);
var
  Layer: TSpringLayer;
  Off: Single;
begin
  Layer := SpringLayerUnbounded(S, 0.0, X0 - Target, V0);
  SpringLayerSample(Layer, T, Off, Vel);
  Pos := Target + Off;
end;

function SpringSettlingDuration(const S: TSpring; Epsilon: Single): Single;
var
  Layer: TSpringLayer;
  Eps: TSpringEps;
begin
  Eps.Pos := Epsilon;
  Eps.Vel := Epsilon * 10.0;
  Layer := SpringLayer(S, 0.0, -1.0, 0.0, Eps);
  Result := Layer.EndTime;
end;

function SpringSettlingDurationFrom(const S: TSpring; FromVal, Velocity, Target, Epsilon: Single): Single;
var
  Layer: TSpringLayer;
  Eps: TSpringEps;
begin
  Eps.Pos := Epsilon;
  Eps.Vel := Epsilon * 10.0;
  Layer := SpringLayer(S, 0.0, FromVal - Target, Velocity, Eps);
  if Layer.EndTime < 0.0 then
    Result := 0.0
  else
    Result := Layer.EndTime;
end;

function SpringPairNew(const Enter, ExitS: TSpring): TSpringPair;
begin
  Result.Enter := Enter;
  Result.ExitSpring := ExitS;
end;

function SpringPairWithExitRatio(const Enter: TSpring; Ratio: Single): TSpringPair;
begin
  Result.Enter := Enter;
  Result.ExitSpring := SpringNew(Enter.Duration * Ratio, Enter.Bounce * 0.5);
end;

end.
