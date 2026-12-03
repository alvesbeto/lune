unit luni_motion_store;

{$mode objfpc}{$H+}

{ AnimationStore and scalar/vector/color track retargeting for Luni.
  Ported from crates/rune-motion/src/store.rs and value.rs.
  Preserves position and velocity continuously when retargeting mid-flight. }

interface

uses
  SysUtils, Math, luni_motion_spring, luni_core_color;

type
  TRectLuni = record
    X, Y, W, H: Single;
  end;

  TScalarTrack = record
    Active: Boolean;
    HasValue: Boolean;
    Target: Single;
    Layer: TSpringLayer;
  end;

  TColorTrack = record
    Active: Boolean;
    HasValue: Boolean;
    Target: TColorLuni;
    TargetOklab: TVec4f; { L*a, a*a, b*a, a }
    Lanes: array[0..3] of TSpringLayer;
  end;

function RectLuni(X, Y, W, H: Single): TRectLuni;
procedure TrackSetScalar(var Track: TScalarTrack; Val: Single);
procedure TrackAnimateScalar(var Track: TScalarTrack; Target: Single; const S: TSpring; Now: Double; InstantIfUnset: Boolean = True);
function TrackSampleScalar(const Track: TScalarTrack; Now: Double; out Vel: Single): Single;
function TrackIsSettled(const Track: TScalarTrack; Now: Double): Boolean;

procedure TrackSetColor(var Track: TColorTrack; const C: TColorLuni);
procedure TrackAnimateColor(var Track: TColorTrack; const Target: TColorLuni; const S: TSpring; Now: Double; InstantIfUnset: Boolean = True);
function TrackSampleColor(const Track: TColorTrack; Now: Double): TColorLuni;
function TrackColorSettled(const Track: TColorTrack; Now: Double): Boolean;

implementation

const
  DEFAULT_EPS: TSpringEps = (Pos: 0.001; Vel: 0.01);
  COLOR_EPS: TSpringEps = (Pos: 0.0005; Vel: 0.005);

function RectLuni(X, Y, W, H: Single): TRectLuni;
begin
  Result.X := X;
  Result.Y := Y;
  Result.W := W;
  Result.H := H;
end;

procedure TrackSetScalar(var Track: TScalarTrack; Val: Single);
begin
  Track.HasValue := True;
  Track.Active := False;
  Track.Target := Val;
  Track.Layer := Default(TSpringLayer);
  Track.Layer.Regime := srRest;
end;

procedure TrackAnimateScalar(var Track: TScalarTrack; Target: Single; const S: TSpring; Now: Double; InstantIfUnset: Boolean);
var
  CurVal, CurVel: Single;
begin
  if (not Track.HasValue) and InstantIfUnset then
  begin
    TrackSetScalar(Track, Target);
    Exit;
  end;
  if Track.HasValue and (Abs(Track.Target - Target) < 1e-6) then
    Exit;

  if Track.HasValue then
    CurVal := TrackSampleScalar(Track, Now, CurVel)
  else
  begin
    CurVal := Target;
    CurVel := 0.0;
  end;

  Track.HasValue := True;
  Track.Target := Target;
  if (S.Duration <= 1e-5) or ((Abs(CurVal - Target) < 1e-6) and (Abs(CurVel) < 1e-6)) then
  begin
    Track.Active := False;
    Track.Layer.Regime := srRest;
    Exit;
  end;

  Track.Layer := SpringLayer(S, Now, CurVal - Target, CurVel, DEFAULT_EPS);
  Track.Active := Track.Layer.Regime <> srRest;
end;

function TrackSampleScalar(const Track: TScalarTrack; Now: Double; out Vel: Single): Single;
var
  Off: Single;
begin
  if not Track.HasValue then
  begin
    Vel := 0.0;
    Exit(0.0);
  end;
  if not Track.Active then
  begin
    Vel := 0.0;
    Exit(Track.Target);
  end;
  SpringLayerSample(Track.Layer, Now, Off, Vel);
  Result := Track.Target + Off;
end;

function TrackIsSettled(const Track: TScalarTrack; Now: Double): Boolean;
begin
  Result := (not Track.Active) or (Track.Layer.Regime = srRest) or (Now >= Track.Layer.EndTime);
end;

function ToPremulOklab(const C: TColorLuni): TVec4f;
var
  Lab: TVec4f;
begin
  Lab := ColorToOklab(C);
  Result[0] := Lab[0] * Lab[3];
  Result[1] := Lab[1] * Lab[3];
  Result[2] := Lab[2] * Lab[3];
  Result[3] := Lab[3];
end;

function FromPremulOklab(const Lanes: TVec4f): TColorLuni;
var
  Al: Single;
  Lab: TVec4f;
begin
  Al := Lanes[3];
  if Al < 0.0 then Al := 0.0
  else if Al > 1.0 then Al := 1.0;
  if Al <= 1e-6 then
    Exit(COLOR_TRANSPARENT);
  Lab[0] := Lanes[0] / Al;
  Lab[1] := Lanes[1] / Al;
  Lab[2] := Lanes[2] / Al;
  Lab[3] := Al;
  Result := ColorFromOklab(Lab);
end;

procedure TrackSetColor(var Track: TColorTrack; const C: TColorLuni);
var
  I: Integer;
begin
  Track.HasValue := True;
  Track.Active := False;
  Track.Target := C;
  Track.TargetOklab := ToPremulOklab(C);
  for I := 0 to 3 do
  begin
    Track.Lanes[I] := Default(TSpringLayer);
    Track.Lanes[I].Regime := srRest;
  end;
end;

procedure TrackAnimateColor(var Track: TColorTrack; const Target: TColorLuni; const S: TSpring; Now: Double; InstantIfUnset: Boolean);
var
  NewOklab, CurOklab: TVec4f;
  CurVel, Off: Single;
  I: Integer;
  Same: Boolean;
begin
  if (not Track.HasValue) and InstantIfUnset then
  begin
    TrackSetColor(Track, Target);
    Exit;
  end;

  NewOklab := ToPremulOklab(Target);
  if Track.HasValue then
  begin
    Same := True;
    for I := 0 to 3 do
      if Abs(Track.TargetOklab[I] - NewOklab[I]) > 1e-5 then
      begin
        Same := False;
        Break;
      end;
    if Same then Exit;
  end;

  Track.HasValue := True;
  Track.Target := Target;
  if S.Duration <= 1e-5 then
  begin
    TrackSetColor(Track, Target);
    Exit;
  end;

  Track.Active := False;
  for I := 0 to 3 do
  begin
    if Track.Lanes[I].Regime <> srRest then
    begin
      SpringLayerSample(Track.Lanes[I], Now, Off, CurVel);
      CurOklab[I] := Track.TargetOklab[I] + Off;
    end
    else
    begin
      CurOklab[I] := Track.TargetOklab[I];
      CurVel := 0.0;
    end;
    Track.Lanes[I] := SpringLayer(S, Now, CurOklab[I] - NewOklab[I], CurVel, COLOR_EPS);
    if Track.Lanes[I].Regime <> srRest then
      Track.Active := True;
  end;
  Track.TargetOklab := NewOklab;
end;

function TrackSampleColor(const Track: TColorTrack; Now: Double): TColorLuni;
var
  Lanes: TVec4f;
  Off, Vel: Single;
  I: Integer;
begin
  if not Track.HasValue then
    Exit(COLOR_TRANSPARENT);
  if not Track.Active then
    Exit(Track.Target);
  for I := 0 to 3 do
  begin
    SpringLayerSample(Track.Lanes[I], Now, Off, Vel);
    Lanes[I] := Track.TargetOklab[I] + Off;
  end;
  Result := FromPremulOklab(Lanes);
end;

function TrackColorSettled(const Track: TColorTrack; Now: Double): Boolean;
var
  I: Integer;
begin
  if not Track.Active then Exit(True);
  for I := 0 to 3 do
    if (Track.Lanes[I].Regime <> srRest) and (Now < Track.Lanes[I].EndTime) then
      Exit(False);
  Result := True;
end;

end.
