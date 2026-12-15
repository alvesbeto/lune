unit port;

{$mode objfpc}{$H+}

{ Walk over growth event sequences (walk.rs subset): subject track vs Dev reference. }

interface

uses
  SysUtils, Math, walk_dev, growth_track, growth_pace, motion_spring;

const
  WALK_DEPTH = 3;

function WalkProbeCappedAlphabetMatchesDev: Boolean;
function WalkProbeDepthIs(const D: Integer): Boolean;

implementation

const
  GROWTH_SPRING_DUR = 0.32;

function SameF32Bits(A, B: Single): Boolean;
begin
  Result := PLongWord(@A)^ = PLongWord(@B)^;
end;

function WalkDevEdgeFeather: TDevEdge;
begin
  Result.MaskMax := 24.0;
  Result.Floor := 0.0;
  Result.Shrink := 300.0;
  Result.CatchUp := 1.0;
  Result.Duration := 1.0;
end;

function WalkSubjectPaced(const T: TGrowTrack): Boolean;
begin
  Result := GrowTrackPaced(T);
end;

function WalkSubjectEnded(const T: TGrowTrack): Single;
begin
  if T.Pace.Kind = pkClimbing then Result := T.Pace.Ended else Result := 0.0;
end;

function WalkCompare(const T: TGrowTrack; const D: TWalkDev): Boolean;
begin
  Result := SameF32Bits(T.H, D.H) and SameF32Bits(T.V, D.V) and SameF32Bits(T.Target, D.Target) and
    SameF32Bits(T.Age, D.Age) and SameF32Bits(T.Mask, D.Mask) and (T.Streaming = D.Streaming) and
    (T.Whole = D.Whole) and SameF32Bits(T.Rate, D.Rate) and (WalkSubjectPaced(T) = D.Paced);
  if Result and D.Paced then
    Result := SameF32Bits(WalkSubjectEnded(T), D.Ended);
end;

procedure WalkDriveSubject(var T: TGrowTrack; EvIdx: Integer; const Spring: TSpring);
var
  Edge: TStreamEdge;
begin
  Edge := StreamEdgeFeather;
  case EvIdx of
    0: GrowTrackSetKind(T, False, False);
    1: GrowTrackSetKind(T, False, True);
    2: GrowTrackSetKind(T, True, False);
    3: GrowTrackRetarget(T, 120.0);
    4: GrowTrackRetarget(T, 640.0);
    5: GrowTrackStepSub(T, Spring, Edge, False);
    6: GrowTrackStepSub(T, Spring, Edge, True);
  else
    ;
  end;
end;

procedure WalkDriveDev(var D: TWalkDev; EvIdx: Integer; const Spring: TSpring);
var
  Edge: TDevEdge;
begin
  Edge := WalkDevEdgeFeather;
  case EvIdx of
    0: WalkDevSetKind(D, False, False);
    1: WalkDevSetKind(D, False, True);
    2: WalkDevSetKind(D, True, False);
    3: WalkDevRetarget(D, 120.0);
    4: WalkDevRetarget(D, 640.0);
    5: WalkDevStep(D, Edge, Spring, False);
    6: WalkDevStep(D, Edge, Spring, True);
  else
    ;
  end;
end;

function WalkCappedEventAt(Idx: Integer): Integer;
const
  CAPPED: array[0..5] of Integer = (0, 1, 3, 4, 5, 6);
begin
  Result := CAPPED[Idx];
end;

function WalkExploreFrom(const T0: TGrowTrack; const D0: TWalkDev; Depth: Integer;
  const Spring: TSpring; CappedOnly: Boolean): Boolean;
var
  Ev, Ei, EvCount: Integer;
  T: TGrowTrack;
  D: TWalkDev;
begin
  if Depth <= 0 then Exit(True);
  if CappedOnly then EvCount := 6 else EvCount := 7;
  for Ei := 0 to EvCount - 1 do
  begin
    if CappedOnly then Ev := WalkCappedEventAt(Ei) else Ev := Ei;
    T := T0;
    D := D0;
    WalkDriveSubject(T, Ev, Spring);
    WalkDriveDev(D, Ev, Spring);
    if not WalkCompare(T, D) then Exit(False);
    if not WalkExploreFrom(T, D, Depth - 1, Spring, CappedOnly) then Exit(False);
  end;
  Result := True;
end;

function WalkProbeCappedAlphabetMatchesDev: Boolean;
var
  Spring: TSpring;
  T: TGrowTrack;
  D: TWalkDev;
  StartH: Single;
  Si: Integer;
begin
  Spring := SpringNew(GROWTH_SPRING_DUR, 0.0);
  for Si := 0 to 1 do
  begin
    if Si = 0 then StartH := 0.0 else StartH := 640.0;
    T := GrowTrackSettled(StartH);
    D := WalkDevSettled(StartH);
    if not WalkExploreFrom(T, D, WALK_DEPTH, Spring, True) then Exit(False);
  end;
  Result := True;
end;

function WalkProbeDepthIs(const D: Integer): Boolean;
begin
  Result := WALK_DEPTH = D;
end;

end.