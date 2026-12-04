unit port;

{$mode objfpc}{$H+}

{ Pure touch geometry and slop helpers from crates/rune/src/runtime/input/touch_machine.rs. }

interface

uses
  luni_edge_drag;

const
  LUNI_TOUCH_SLOP = 8.0;
  LUNI_PAN_SLOP = 8.0;
  LUNI_SPAN_SLOP = 16.0;
  LUNI_MIN_SPAN = 16.0;
  LUNI_ROTATE_SLOP_DEG = 8.0;
  LUNI_FLING_HOLD = 0.1;

  { Bitmask: `TouchEffect` ordinals from step_touch SecondDown / two_finger_end (bridge only). }
  STEP_EFFECT_CANCEL_HOLD = 1;
  STEP_EFFECT_END_SCROLL = 2;
  STEP_EFFECT_CANCEL_POINTER = 4;
  STEP_EFFECT_WHEEL_ENDED = 8;
  STEP_EFFECT_MAGNIFY_ENDED = 16;
  STEP_EFFECT_ROTATE_ENDED = 32;
  STEP_EFFECT_CLEAR_TITLEBAR = 64;
  STEP_EFFECT_COMMIT_HOLD = 128;
  STEP_EFFECT_START_WINDOW_DRAG = 256;
  { `step_single_move` / `step_single_end` effect bits (bridge parity). }
  STEP_EFFECT_EDGE_DRAG_DOWN = 512;
  STEP_EFFECT_EDGE_DRAG_UP = 1024;
  STEP_EFFECT_EDGE_DRAG_MOVE = 2048;
  STEP_EFFECT_COMMIT_WINDOW_DRAG_TAP = 4096;
  STEP_EFFECT_RELEASE_WITHOUT_CLICK = 8192;
  STEP_EFFECT_COMMIT_TAP = 16384;
  STEP_EFFECT_POINTER_MOVE = 32768;
  STEP_EFFECT_POINTER_UP = 65536;
  STEP_EFFECT_POINTER_LEAVE = 131072;
  STEP_EFFECT_BEGIN_PAN = 262144;
  STEP_EFFECT_CANCEL_DRAG = 524288;
  STEP_EFFECT_CLAIM_DRAG = 1048576;
  STEP_EFFECT_BEGIN_TOUCH_SELECTION_DRAG = 2097152;
  STEP_EFFECT_PAN_MOVE = 4194304;

  { `step_two_finger_move` gesture emit flags (bridge / orchestrator). }
  GESTURE_EMIT_WHEEL_BEGAN = 1;
  GESTURE_EMIT_WHEEL_MOVED = 2;
  GESTURE_EMIT_MAGNIFY_BEGAN = 4;
  GESTURE_EMIT_MAGNIFY_MOVED = 8;
  GESTURE_EMIT_ROTATE_BEGAN = 16;
  GESTURE_EMIT_ROTATE_MOVED = 32;
  GESTURE_EMIT_WHEEL_BEGAN_PINCH_ARM = 64;

  { Mirrors TouchState tags in touch_machine.rs `step_touch`. }
  tstIdle = 0;
  tstSingle = 1;
  tstTwoFinger = 2;
  tstPostPinch = 3;

  { Subset of Mode ordinals for hold_eligible / bridge tests. }
  tmPending = 0;
  tmWindowDragPending = 1;
  tmWindowDragging = 2;
  tmDrag = 3;
  tmPan = 4;
  tmMenu = 5;
  tmEdge = 6;
  tmCancelled = 7;

  ttmNone = 0;
  ttmPending = 1;
  ttmPan = 2;
  ttmEdge = 3;
  ttmPinch = 4;
  ttmPostPinch = 5;
  ttmWindowDragPending = 6;
  ttmWindowDragging = 7;
  ttmMenu = 8;
  ttmCancelled = 9;

  pchDisabled = 0;
  pchArmed = 1;
  pchActive = 2;

type
  TPinchChannel = record
    Mode: Integer;
    InitialSpan: Single;
    PrevSpan: Single;
  end;

  TPanChannel = record
    Mode: Integer;
    InitialMidX: Single;
    InitialMidY: Single;
    PrevMidX: Single;
    PrevMidY: Single;
  end;

  TRotateChannel = record
    Mode: Integer;
    Anchored: Boolean;
    PrevAngle: Single;
    Cumulative: Single;
  end;

  TTwoFingerGestureState = record
    FirstId, SecondId: QWord;
    FirstX, FirstY, SecondX, SecondY: Single;
    InitialMidX, InitialMidY: Single;
    Pan: TPanChannel;
    Pinch: TPinchChannel;
    Rotate: TRotateChannel;
  end;

function TouchMidpointX(AX, AY, BX, BY: Single): Single;
function TouchMidpointY(AX, AY, BX, BY: Single): Single;
function TouchSpan(AX, AY, BX, BY: Single): Single;
function TouchTravelHypot(OX, OY, PX, PY: Single): Single;
function TouchCrossesSlop(OX, OY, PX, PY: Single): Boolean;
function FingerAngleDeg(AX, AY, BX, BY: Single): Single;
function WrapDeg(Deg: Single): Single;
function ModeHoldEligible(ModeTag: Integer): Boolean;
function ModePinchEligible(ModeTag: Integer): Boolean;
function TouchPanVerticalBias(DX, DY: Single): Boolean;
function TouchPanHorizontalBias(DX, DY: Single): Boolean;
{ Rune `Mode::pinch_eligible` mapped to Luni runtime touch modes (`ttm*` ordinals). }
function RuntimeTouchPinchEligible(TouchMode: Integer): Boolean;
function RuntimeTouchModeToFingerMode(TouchMode: Integer): Integer;
function FingerModeToRuntimeTouchMode(ModeTag: Integer): Integer;

procedure PinchChannelDisable(var Ch: TPinchChannel);
procedure PinchChannelArm(var Ch: TPinchChannel; InitialSpan: Single);
function PinchWithinSpanSlop(InitialSpan, RawSpan: Single): Boolean;
function PinchFirstMoveDelta(InitialSpan, RawSpan: Single; out Delta: Single): Boolean;
function PinchActiveMoveDelta(PrevSpan, RawSpan: Single): Single;
{ Port of `step_pinch_channel` (touch_machine.rs). Result = gesture began this step. }
function PinchChannelStep(var Ch: TPinchChannel; RawSpan: Single;
  out EmitBegan, EmitMoved: Boolean; out MoveDelta: Single): Boolean;

procedure PanChannelDisable(var Ch: TPanChannel);
procedure PanChannelArm(var Ch: TPanChannel; InitialMidX, InitialMidY: Single);
{ Port of `step_pan_channel` (touch_machine.rs). }
procedure PanChannelStep(var Ch: TPanChannel; MidX, MidY: Single;
  out EmitBegan, EmitMoved: Boolean; out MoveDx, MoveDy: Single);
procedure PanChannelActivateAtMid(var Ch: TPanChannel; MidX, MidY: Single);
function PanMidpointWithinPanSlop(IX, IY, MX, MY: Single): Boolean;
function PanSlopSubtractMove(IX, IY, MX, MY: Single; out Dx, Dy: Single): Boolean;

procedure RotateChannelDisable(var Ch: TRotateChannel);
procedure RotateChannelArm(var Ch: TRotateChannel; InitialSpan, AX, AY, BX, BY: Single);
procedure RotateChannelStep(var Ch: TRotateChannel; RawSpan, AX, AY, BX, BY: Single;
  out EmitBegan, EmitMoved: Boolean; out MoveDegrees: Single);
function RotateTwistWithinSlop(CumulativeDeg: Single): Boolean;
function RotateExcessPastSlop(CumulativeDeg: Single): Single;

function TwoFingerTargetsAny(HasWheel, HasMagnify, HasRotate: Boolean): Boolean;
function SecondDownStartsPinch(ModeTag: Integer; FirstContactId, SecondContactId: QWord;
  HasWheel, HasMagnify, HasRotate: Boolean): Boolean;
procedure TwoFingerLiftMidpoint(RemX, RemY, LiftX, LiftY: Single; Cancelled: Boolean;
  FallbackMidX, FallbackMidY: Single; out MidX, MidY: Single);
function PostPinchContactUpdate(ActiveContactId, MoveContactId: QWord; NewX, NewY: Single;
  var PosX, PosY: Single): Boolean;

function TouchPanAlongDelta(Horizontal: Boolean; DX, DY: Single): Single;
function TouchFlingVelocityAtEnd(IsPan, Cancelled: Boolean; Velocity, LiftTime,
  LastMoveTime: Double): Single;
procedure TouchLiftReleasePoint(IsPan: Boolean; OriginX, OriginY, PosX, PosY: Single;
  out RX, RY: Single);
procedure PendingSlopPickMode(HorizontalBias, HasAcrossScroll, HasVerticalScroll,
  TapFocus: Boolean; out ModeTag: Integer; out SelectionDrag: Boolean);
function EdgeSlopClaimNode(CandLeft, CandRight, CandTop, CandBottom: Integer; DX, DY: Single;
  out NodeId: Integer): Boolean;
function TwoFingerApplyMove(FirstId, SecondId, MoveId: QWord;
  var FirstX, FirstY, SecondX, SecondY: Single; MoveX, MoveY: Single;
  out MidX, MidY, Span: Single): Boolean;
function StepTouchSecondDownEffects(FromPostPinch: Boolean): Integer;
function StepTouchTwoFingerEndEffects(PanActive, PinchActive, RotateActive: Boolean): Integer;
function StepTouchHoldFiredEffects(HoldEligible, WasWindowDragPending: Boolean): Integer;
function StepTouchHoldFiredMode(HoldEligible: Boolean): Integer;
function StepTouchWindowDragSlopEffects(CrossedSlop, WindowDragPending: Boolean): Integer;
function StepTouchSingleEndBaseEffects: Integer;
function StepTouchSingleEndEffects(ModeTag: Integer; Cancelled, TapFocus: Boolean): Integer;
function StepTouchPendingEdgeSlopEffects: Integer;
procedure StepTouchPendingSlopCross(PressDrags, DragAxisMatches, HorizontalBias,
  HasAcrossScroll, HasVerticalScroll, HasClaimNode, TapFocus: Boolean;
  out NewMode: Integer; out Effects: Integer);
function StepTouchSingleMoveTailEffects(ModeTag: Integer): Integer;
procedure StepTouchSingleMoveStep(var ModeTag: Integer; OriginX, OriginY, PosX, PosY: Single;
  HasSlopResolution, PressDrags, DragAxisMatches, HorizontalBias, HasAcrossScroll,
  HasVerticalScroll, HasClaimNode, TapFocus, HasEdgeClaim: Boolean; out Effects: Integer);
procedure StepTouchOnSingleEnd(var StateTag: Integer; ModeTag: Integer; Cancelled,
  TapFocus: Boolean; out Effects: Integer);
procedure StepTouchOnHoldFired(var ModeTag: Integer; HoldEligible, WasWindowDragPending: Boolean;
  out Effects: Integer);
procedure StepTouchStartSingle(var StateTag: Integer);
function StepTouchSecondDownTransition(var StateTag: Integer; FromPostPinch, PinchEligible,
  HasTargets: Boolean): Integer;
procedure StepTouchPostPinchEnd(var StateTag: Integer);
procedure StepTouchTwoFingerToPostPinch(var StateTag: Integer);
function TwoFingerRemainingContact(LiftContactId, FirstId, SecondId: QWord;
  FirstX, FirstY, SecondX, SecondY: Single; out RemainingId: QWord;
  out RemX, RemY: Single): Boolean;
procedure TwoFingerGestureInit(var G: TTwoFingerGestureState; FirstId, SecondId: QWord;
  FirstX, FirstY, SecondX, SecondY: Single; HasWheel, HasMagnify, HasRotate: Boolean);
function StepTouchTwoFingerMoveStep(var G: TTwoFingerGestureState; MoveId: QWord; MoveX,
  MoveY: Single; out EmitMask: Integer; out MagnifyDelta, PanDx, PanDy, RotateDeg: Single): Boolean;
procedure StepTouchOnTwoFingerEnd(var StateTag: Integer; const G: TTwoFingerGestureState;
  LiftContactId: QWord; out Effects: Integer; out RemainingId: QWord; out RemX, RemY: Single);

{ Re-export edge_drag.rs pure helpers (see luni_edge_drag.pas). }
function MovesAwayEdge(DX, DY: Single; out Edge: TLuniSwipeEdge): Boolean;
function InEdgeZone(Edge: TLuniSwipeEdge; BandWidth, ViewportW, ViewportH: Single;
  SafeTop, SafeRight, SafeBottom, SafeLeft, X, Y: Single): Boolean;

function MovesAwayEdgeOrd(DX, DY: Single): Integer;
function InEdgeZoneOrd(EdgeOrd: Integer; BandWidth, ViewportW, ViewportH: Single;
  SafeTop, SafeRight, SafeBottom, SafeLeft, X, Y: Single): Integer;

implementation

uses
  Math, SysUtils;

function TouchMidpointX(AX, AY, BX, BY: Single): Single;
begin
  Result := (AX + BX) * 0.5;
end;

function TouchMidpointY(AX, AY, BX, BY: Single): Single;
begin
  Result := (AY + BY) * 0.5;
end;

function TouchSpan(AX, AY, BX, BY: Single): Single;
begin
  Result := Sqrt(Sqr(AX - BX) + Sqr(AY - BY));
end;

function TouchTravelHypot(OX, OY, PX, PY: Single): Single;
begin
  Result := Sqrt(Sqr(PX - OX) + Sqr(PY - OY));
end;

function TouchCrossesSlop(OX, OY, PX, PY: Single): Boolean;
begin
  Result := TouchTravelHypot(OX, OY, PX, PY) > LUNI_TOUCH_SLOP;
end;

function FingerAngleDeg(AX, AY, BX, BY: Single): Single;
begin
  Result := RadToDeg(ArcTan2(-(BY - AY), BX - AX));
end;

function WrapDeg(Deg: Single): Single;
var
  R: Single;
begin
  if IsNan(Deg) or IsInfinite(Deg) then
    Exit(0.0);
  R := (Deg + 180.0) - Floor((Deg + 180.0) / 360.0) * 360.0 - 180.0;
  if Abs(R + 180.0) < 1e-9 then
    Result := 180.0
  else
    Result := R;
end;

function ModeHoldEligible(ModeTag: Integer): Boolean;
begin
  Result := (ModeTag = tmPending) or (ModeTag = tmWindowDragPending);
end;

function ModePinchEligible(ModeTag: Integer): Boolean;
begin
  Result := not ((ModeTag = tmWindowDragging) or (ModeTag = tmEdge) or
    (ModeTag = tmCancelled) or (ModeTag = tmMenu));
end;

function TouchPanVerticalBias(DX, DY: Single): Boolean;
begin
  Result := Abs(DY) >= Abs(DX);
end;

function TouchPanHorizontalBias(DX, DY: Single): Boolean;
begin
  Result := Abs(DX) > Abs(DY);
end;

function RuntimeTouchPinchEligible(TouchMode: Integer): Boolean;
begin
  case TouchMode of
    ttmPending, ttmPan, ttmPostPinch: Result := True;
  else
    Result := False;
  end;
end;

function RuntimeTouchModeToFingerMode(TouchMode: Integer): Integer;
begin
  case TouchMode of
    ttmPending: Result := tmPending;
    ttmPan: Result := tmPan;
    ttmPostPinch: Result := tmPending;
    ttmEdge: Result := tmEdge;
    ttmWindowDragPending: Result := tmWindowDragPending;
    ttmWindowDragging: Result := tmWindowDragging;
    ttmMenu: Result := tmMenu;
    ttmCancelled: Result := tmCancelled;
  else
    Result := tmPending;
  end;
end;

function FingerModeToRuntimeTouchMode(ModeTag: Integer): Integer;
begin
  case ModeTag of
    tmPending: Result := ttmPending;
    tmPan: Result := ttmPan;
    tmEdge: Result := ttmEdge;
    tmWindowDragPending: Result := ttmWindowDragPending;
    tmWindowDragging: Result := ttmWindowDragging;
    tmMenu: Result := ttmMenu;
    tmCancelled: Result := ttmCancelled;
    tmDrag: Result := ttmPending;
  else
    Result := ttmPending;
  end;
end;

procedure PinchChannelDisable(var Ch: TPinchChannel);
begin
  Ch.Mode := pchDisabled;
  Ch.InitialSpan := 0.0;
  Ch.PrevSpan := 0.0;
end;

procedure PinchChannelArm(var Ch: TPinchChannel; InitialSpan: Single);
begin
  Ch.Mode := pchArmed;
  Ch.InitialSpan := InitialSpan;
  Ch.PrevSpan := InitialSpan;
end;

function PinchClampSpan(RawSpan: Single): Single;
begin
  if RawSpan < LUNI_MIN_SPAN then
    Result := LUNI_MIN_SPAN
  else
    Result := RawSpan;
end;

function PinchWithinSpanSlop(InitialSpan, RawSpan: Single): Boolean;
begin
  Result := Abs(RawSpan - InitialSpan) <= LUNI_SPAN_SLOP;
end;

function PinchFirstMoveDelta(InitialSpan, RawSpan: Single; out Delta: Single): Boolean;
var
  Diff, Boundary, Curr: Single;
begin
  Result := False;
  Diff := RawSpan - InitialSpan;
  if Abs(Diff) <= LUNI_SPAN_SLOP then Exit;
  if Diff > 0.0 then
    Boundary := Max(InitialSpan + LUNI_SPAN_SLOP, LUNI_MIN_SPAN)
  else
    Boundary := Max(InitialSpan - LUNI_SPAN_SLOP, LUNI_MIN_SPAN);
  Curr := PinchClampSpan(RawSpan);
  Delta := Curr / Boundary - 1.0;
  Result := True;
end;

function PinchActiveMoveDelta(PrevSpan, RawSpan: Single): Single;
var
  Curr: Single;
begin
  Curr := PinchClampSpan(RawSpan);
  Result := Curr / PrevSpan - 1.0;
end;

function PinchChannelStep(var Ch: TPinchChannel; RawSpan: Single;
  out EmitBegan, EmitMoved: Boolean; out MoveDelta: Single): Boolean;
var
  Diff, Boundary, Curr, Delta: Single;
  Initial: Single;
begin
  EmitBegan := False;
  EmitMoved := False;
  MoveDelta := 0.0;
  Result := False;
  if Ch.Mode = pchDisabled then Exit;
  if IsNan(RawSpan) or IsInfinite(RawSpan) then Exit;
  if Ch.Mode = pchArmed then
  begin
    Initial := Ch.InitialSpan;
    if IsNan(Initial) or IsInfinite(Initial) then
      Initial := RawSpan;
    Diff := RawSpan - Initial;
    if Abs(Diff) <= LUNI_SPAN_SLOP then
    begin
      if IsNan(Ch.InitialSpan) or IsInfinite(Ch.InitialSpan) then
        Ch.InitialSpan := Initial;
      Exit;
    end;
    if Diff > 0.0 then
      Boundary := Max(Initial + LUNI_SPAN_SLOP, LUNI_MIN_SPAN)
    else
      Boundary := Max(Initial - LUNI_SPAN_SLOP, LUNI_MIN_SPAN);
    Curr := PinchClampSpan(RawSpan);
    Delta := Curr / Boundary - 1.0;
    if IsNan(Delta) or IsInfinite(Delta) then Delta := 0.0;
    Ch.Mode := pchActive;
    Ch.PrevSpan := Curr;
    EmitBegan := True;
    EmitMoved := True;
    MoveDelta := Delta;
    Exit(True);
  end;
  if Ch.Mode = pchActive then
  begin
    Curr := PinchClampSpan(RawSpan);
    Delta := Curr / Ch.PrevSpan - 1.0;
    if IsNan(Delta) or IsInfinite(Delta) then Delta := 0.0;
    Ch.PrevSpan := Curr;
    EmitMoved := True;
    MoveDelta := Delta;
  end;
end;

procedure PanChannelDisable(var Ch: TPanChannel);
begin
  Ch.Mode := pchDisabled;
  Ch.InitialMidX := 0.0;
  Ch.InitialMidY := 0.0;
  Ch.PrevMidX := 0.0;
  Ch.PrevMidY := 0.0;
end;

procedure PanChannelArm(var Ch: TPanChannel; InitialMidX, InitialMidY: Single);
begin
  Ch.Mode := pchArmed;
  Ch.InitialMidX := InitialMidX;
  Ch.InitialMidY := InitialMidY;
  Ch.PrevMidX := InitialMidX;
  Ch.PrevMidY := InitialMidY;
end;

procedure PanChannelActivateAtMid(var Ch: TPanChannel; MidX, MidY: Single);
begin
  Ch.Mode := pchActive;
  Ch.PrevMidX := MidX;
  Ch.PrevMidY := MidY;
end;

procedure PanChannelStep(var Ch: TPanChannel; MidX, MidY: Single;
  out EmitBegan, EmitMoved: Boolean; out MoveDx, MoveDy: Single);
var
  Dx0, Dy0, Dist, Scale: Single;
begin
  EmitBegan := False;
  EmitMoved := False;
  MoveDx := 0.0;
  MoveDy := 0.0;
  if Ch.Mode = pchDisabled then Exit;
  if Ch.Mode = pchArmed then
  begin
    Dx0 := MidX - Ch.InitialMidX;
    Dy0 := MidY - Ch.InitialMidY;
    Dist := Sqrt(Sqr(Dx0) + Sqr(Dy0));
    if IsNan(Dist) or IsInfinite(Dist) or (Dist <= LUNI_PAN_SLOP) then Exit;
    Scale := (Dist - LUNI_PAN_SLOP) / Dist;
    MoveDx := Dx0 * Scale;
    MoveDy := Dy0 * Scale;
    Ch.Mode := pchActive;
    Ch.PrevMidX := MidX;
    Ch.PrevMidY := MidY;
    EmitBegan := True;
    EmitMoved := True;
    Exit;
  end;
  if Ch.Mode = pchActive then
  begin
    MoveDx := MidX - Ch.PrevMidX;
    MoveDy := MidY - Ch.PrevMidY;
    Ch.PrevMidX := MidX;
    Ch.PrevMidY := MidY;
    if (MoveDx = 0.0) and (MoveDy = 0.0) then Exit;
    if IsNan(MoveDx) or IsNan(MoveDy) or IsInfinite(MoveDx) or IsInfinite(MoveDy) then Exit;
    EmitMoved := True;
  end;
end;

function PanMidpointWithinPanSlop(IX, IY, MX, MY: Single): Boolean;
var
  Dist: Single;
begin
  Dist := Sqrt(Sqr(MX - IX) + Sqr(MY - IY));
  Result := (not IsNan(Dist)) and (not IsInfinite(Dist)) and (Dist <= LUNI_PAN_SLOP);
end;

function PanSlopSubtractMove(IX, IY, MX, MY: Single; out Dx, Dy: Single): Boolean;
var
  Dx0, Dy0, Dist, Scale: Single;
begin
  Result := False;
  Dx := 0.0;
  Dy := 0.0;
  Dx0 := MX - IX;
  Dy0 := MY - IY;
  Dist := Sqrt(Sqr(Dx0) + Sqr(Dy0));
  if IsNan(Dist) or IsInfinite(Dist) or (Dist <= LUNI_PAN_SLOP) then Exit;
  Scale := (Dist - LUNI_PAN_SLOP) / Dist;
  Dx := Dx0 * Scale;
  Dy := Dy0 * Scale;
  Result := True;
end;

procedure RotateChannelDisable(var Ch: TRotateChannel);
begin
  Ch.Mode := pchDisabled;
  Ch.Anchored := False;
  Ch.PrevAngle := 0.0;
  Ch.Cumulative := 0.0;
end;

procedure RotateChannelArm(var Ch: TRotateChannel; InitialSpan, AX, AY, BX, BY: Single);
var
  Angle: Single;
begin
  Ch.Mode := pchArmed;
  Ch.Cumulative := 0.0;
  if (not IsNan(InitialSpan)) and (not IsInfinite(InitialSpan)) and
    (InitialSpan >= LUNI_MIN_SPAN) then
  begin
    Angle := FingerAngleDeg(AX, AY, BX, BY);
    if IsNan(Angle) or IsInfinite(Angle) then
    begin
      Ch.Anchored := False;
      Ch.PrevAngle := 0.0;
    end
    else
    begin
      Ch.Anchored := True;
      Ch.PrevAngle := Angle;
    end;
  end
  else
  begin
    Ch.Anchored := False;
    Ch.PrevAngle := 0.0;
  end;
end;

procedure RotateChannelStep(var Ch: TRotateChannel; RawSpan, AX, AY, BX, BY: Single;
  out EmitBegan, EmitMoved: Boolean; out MoveDegrees: Single);
var
  Angle, NextCum, Excess, Step: Single;
begin
  EmitBegan := False;
  EmitMoved := False;
  MoveDegrees := 0.0;
  if Ch.Mode = pchDisabled then Exit;
  if IsNan(RawSpan) or IsInfinite(RawSpan) or (RawSpan < LUNI_MIN_SPAN) then Exit;
  Angle := FingerAngleDeg(AX, AY, BX, BY);
  if IsNan(Angle) or IsInfinite(Angle) then Exit;
  if Ch.Mode = pchArmed then
  begin
    if not Ch.Anchored then
    begin
      Ch.Anchored := True;
      Ch.PrevAngle := Angle;
      Ch.Cumulative := 0.0;
      Exit;
    end;
    NextCum := Ch.Cumulative + WrapDeg(Angle - Ch.PrevAngle);
    if Abs(NextCum) <= LUNI_ROTATE_SLOP_DEG then
    begin
      Ch.PrevAngle := Angle;
      Ch.Cumulative := NextCum;
      Exit;
    end;
    if NextCum > 0.0 then
      Excess := NextCum - LUNI_ROTATE_SLOP_DEG
    else
      Excess := NextCum + LUNI_ROTATE_SLOP_DEG;
    Ch.Mode := pchActive;
    Ch.PrevAngle := Angle;
    EmitBegan := True;
    EmitMoved := True;
    MoveDegrees := Excess;
    Exit;
  end;
  if Ch.Mode = pchActive then
  begin
    Step := WrapDeg(Angle - Ch.PrevAngle);
    Ch.PrevAngle := Angle;
    if Step = 0.0 then Exit;
    EmitMoved := True;
    MoveDegrees := Step;
  end;
end;

function RotateTwistWithinSlop(CumulativeDeg: Single): Boolean;
begin
  Result := Abs(CumulativeDeg) <= LUNI_ROTATE_SLOP_DEG;
end;

function RotateExcessPastSlop(CumulativeDeg: Single): Single;
begin
  if Abs(CumulativeDeg) <= LUNI_ROTATE_SLOP_DEG then
    Result := 0.0
  else if CumulativeDeg > 0.0 then
    Result := CumulativeDeg - LUNI_ROTATE_SLOP_DEG
  else
    Result := CumulativeDeg + LUNI_ROTATE_SLOP_DEG;
end;

function TwoFingerTargetsAny(HasWheel, HasMagnify, HasRotate: Boolean): Boolean;
begin
  Result := HasWheel or HasMagnify or HasRotate;
end;

function SecondDownStartsPinch(ModeTag: Integer; FirstContactId, SecondContactId: QWord;
  HasWheel, HasMagnify, HasRotate: Boolean): Boolean;
begin
  Result := (SecondContactId <> FirstContactId) and ModePinchEligible(ModeTag) and
    TwoFingerTargetsAny(HasWheel, HasMagnify, HasRotate);
end;

procedure TwoFingerLiftMidpoint(RemX, RemY, LiftX, LiftY: Single; Cancelled: Boolean;
  FallbackMidX, FallbackMidY: Single; out MidX, MidY: Single);
begin
  if Cancelled or IsNan(LiftX) or IsNan(LiftY) or IsInfinite(LiftX) or IsInfinite(LiftY) then
  begin
    MidX := FallbackMidX;
    MidY := FallbackMidY;
  end
  else
  begin
    MidX := TouchMidpointX(RemX, RemY, LiftX, LiftY);
    MidY := TouchMidpointY(RemX, RemY, LiftX, LiftY);
  end;
end;

function PostPinchContactUpdate(ActiveContactId, MoveContactId: QWord; NewX, NewY: Single;
  var PosX, PosY: Single): Boolean;
begin
  Result := False;
  if ActiveContactId <> MoveContactId then Exit;
  if IsNan(NewX) or IsNan(NewY) or IsInfinite(NewX) or IsInfinite(NewY) then Exit;
  PosX := NewX;
  PosY := NewY;
  Result := True;
end;

function TouchPanAlongDelta(Horizontal: Boolean; DX, DY: Single): Single;
begin
  if Horizontal then
    Result := DX
  else
    Result := DY;
end;

function TouchFlingVelocityAtEnd(IsPan, Cancelled: Boolean; Velocity, LiftTime,
  LastMoveTime: Double): Single;
begin
  if IsPan and (not Cancelled) and (LiftTime - LastMoveTime < LUNI_FLING_HOLD) then
    Result := Velocity
  else
    Result := 0.0;
end;

procedure TouchLiftReleasePoint(IsPan: Boolean; OriginX, OriginY, PosX, PosY: Single;
  out RX, RY: Single);
begin
  if IsPan then
  begin
    RX := OriginX;
    RY := OriginY;
  end
  else
  begin
    RX := PosX;
    RY := PosY;
  end;
end;

procedure PendingSlopPickMode(HorizontalBias, HasAcrossScroll, HasVerticalScroll,
  TapFocus: Boolean; out ModeTag: Integer; out SelectionDrag: Boolean);
begin
  SelectionDrag := False;
  if HorizontalBias and HasAcrossScroll then
    ModeTag := tmPan
  else if (not HorizontalBias) and HasVerticalScroll then
    ModeTag := tmPan
  else
  begin
    ModeTag := tmDrag;
    SelectionDrag := TapFocus and (not HasAcrossScroll) and (not HasVerticalScroll);
  end;
end;

function EdgeSlopClaimNode(CandLeft, CandRight, CandTop, CandBottom: Integer; DX, DY: Single;
  out NodeId: Integer): Boolean;
var
  Edge: TLuniSwipeEdge;
begin
  Result := False;
  NodeId := -1;
  if not MovesAwayEdge(DX, DY, Edge) then Exit;
  case Edge of
    seLeft: NodeId := CandLeft;
    seRight: NodeId := CandRight;
    seTop: NodeId := CandTop;
    seBottom: NodeId := CandBottom;
  end;
  Result := NodeId >= 0;
end;

function TwoFingerApplyMove(FirstId, SecondId, MoveId: QWord;
  var FirstX, FirstY, SecondX, SecondY: Single; MoveX, MoveY: Single;
  out MidX, MidY, Span: Single): Boolean;
begin
  Result := False;
  if MoveId = FirstId then
  begin
    FirstX := MoveX;
    FirstY := MoveY;
    Result := True;
  end
  else if MoveId = SecondId then
  begin
    SecondX := MoveX;
    SecondY := MoveY;
    Result := True;
  end
  else
    Exit;
  MidX := TouchMidpointX(FirstX, FirstY, SecondX, SecondY);
  MidY := TouchMidpointY(FirstX, FirstY, SecondX, SecondY);
  Span := TouchSpan(FirstX, FirstY, SecondX, SecondY);
end;

function StepTouchSecondDownEffects(FromPostPinch: Boolean): Integer;
begin
  Result := 0;
  if not FromPostPinch then
    Result := STEP_EFFECT_CANCEL_HOLD or STEP_EFFECT_END_SCROLL or STEP_EFFECT_CANCEL_POINTER;
end;

function StepTouchTwoFingerEndEffects(PanActive, PinchActive, RotateActive: Boolean): Integer;
begin
  Result := 0;
  if PanActive then
    Result := Result or STEP_EFFECT_WHEEL_ENDED;
  if PinchActive then
    Result := Result or STEP_EFFECT_MAGNIFY_ENDED;
  if RotateActive then
    Result := Result or STEP_EFFECT_ROTATE_ENDED;
end;

function StepTouchHoldFiredEffects(HoldEligible, WasWindowDragPending: Boolean): Integer;
begin
  Result := 0;
  if not HoldEligible then Exit;
  Result := STEP_EFFECT_END_SCROLL or STEP_EFFECT_COMMIT_HOLD;
  if WasWindowDragPending then
    Result := Result or STEP_EFFECT_CLEAR_TITLEBAR;
end;

function StepTouchHoldFiredMode(HoldEligible: Boolean): Integer;
begin
  if HoldEligible then Result := tmMenu else Result := -1;
end;

function StepTouchWindowDragSlopEffects(CrossedSlop, WindowDragPending: Boolean): Integer;
begin
  Result := 0;
  if CrossedSlop and WindowDragPending then
    Result := STEP_EFFECT_START_WINDOW_DRAG or STEP_EFFECT_CANCEL_HOLD;
end;

function StepTouchSingleEndBaseEffects: Integer;
begin
  Result := STEP_EFFECT_CANCEL_HOLD or STEP_EFFECT_END_SCROLL;
end;

function StepTouchSingleEndEffects(ModeTag: Integer; Cancelled, TapFocus: Boolean): Integer;
begin
  Result := STEP_EFFECT_CANCEL_HOLD or STEP_EFFECT_END_SCROLL;
  if ModeTag = tmEdge then
    Result := Result or STEP_EFFECT_EDGE_DRAG_UP;
  if Cancelled or (ModeTag = tmWindowDragging) then
    Exit(Result or STEP_EFFECT_CANCEL_POINTER);
  if ModeTag = tmWindowDragPending then
    Exit(Result or STEP_EFFECT_COMMIT_WINDOW_DRAG_TAP or STEP_EFFECT_RELEASE_WITHOUT_CLICK);
  if (ModeTag = tmMenu) or (ModeTag = tmEdge) or (ModeTag = tmCancelled) then
    Exit(Result or STEP_EFFECT_RELEASE_WITHOUT_CLICK);
  if (ModeTag = tmPending) and TapFocus then
    Result := Result or STEP_EFFECT_COMMIT_TAP;
  if ModeTag = tmDrag then
    Result := Result or STEP_EFFECT_POINTER_MOVE;
  Result := Result or STEP_EFFECT_POINTER_UP or STEP_EFFECT_POINTER_LEAVE;
end;

function StepTouchPendingEdgeSlopEffects: Integer;
begin
  Result := STEP_EFFECT_CANCEL_HOLD or STEP_EFFECT_END_SCROLL or STEP_EFFECT_CANCEL_POINTER or
    STEP_EFFECT_EDGE_DRAG_DOWN;
end;

procedure StepTouchPendingSlopCross(PressDrags, DragAxisMatches, HorizontalBias,
  HasAcrossScroll, HasVerticalScroll, HasClaimNode, TapFocus: Boolean;
  out NewMode: Integer; out Effects: Integer);
var
  SelDrag: Boolean;
begin
  Effects := STEP_EFFECT_CANCEL_HOLD;
  NewMode := tmPending;
  if PressDrags then
  begin
    if DragAxisMatches then
      NewMode := tmDrag
    else
    begin
      Effects := Effects or STEP_EFFECT_CANCEL_DRAG;
      if HorizontalBias and HasAcrossScroll then
      begin
        Effects := Effects or STEP_EFFECT_BEGIN_PAN;
        NewMode := tmPan;
      end
      else if (not HorizontalBias) and HasVerticalScroll then
      begin
        Effects := Effects or STEP_EFFECT_BEGIN_PAN;
        NewMode := tmPan;
      end
      else
      begin
        Effects := Effects or STEP_EFFECT_END_SCROLL;
        NewMode := tmCancelled;
      end;
    end;
  end
  else if HasClaimNode then
  begin
    Effects := Effects or STEP_EFFECT_END_SCROLL or STEP_EFFECT_CLAIM_DRAG;
    NewMode := tmDrag;
  end
  else
  begin
    Effects := Effects or STEP_EFFECT_BEGIN_PAN;
    PendingSlopPickMode(HorizontalBias, HasAcrossScroll, HasVerticalScroll, TapFocus,
      NewMode, SelDrag);
    if SelDrag then
      Effects := Effects or STEP_EFFECT_BEGIN_TOUCH_SELECTION_DRAG;
  end;
end;

function StepTouchSingleMoveTailEffects(ModeTag: Integer): Integer;
begin
  case ModeTag of
    tmPan: Result := STEP_EFFECT_PAN_MOVE;
    tmDrag: Result := STEP_EFFECT_POINTER_MOVE;
    tmEdge: Result := STEP_EFFECT_EDGE_DRAG_MOVE;
  else
    Result := 0;
  end;
end;

procedure StepTouchSingleMoveStep(var ModeTag: Integer; OriginX, OriginY, PosX, PosY: Single;
  HasSlopResolution, PressDrags, DragAxisMatches, HorizontalBias, HasAcrossScroll,
  HasVerticalScroll, HasClaimNode, TapFocus, HasEdgeClaim: Boolean; out Effects: Integer);
var
  Crossed: Boolean;
  NewMode, CrossFx: Integer;
begin
  Effects := 0;
  Crossed := TouchCrossesSlop(OriginX, OriginY, PosX, PosY);
  if (ModeTag = tmWindowDragPending) and Crossed then
  begin
    ModeTag := tmWindowDragging;
    Effects := StepTouchWindowDragSlopEffects(True, True);
    Exit;
  end;
  if (ModeTag = tmPending) and Crossed and HasEdgeClaim then
  begin
    ModeTag := tmEdge;
    Effects := StepTouchPendingEdgeSlopEffects or StepTouchSingleMoveTailEffects(tmEdge);
    Exit;
  end;
  if (ModeTag = tmPending) and Crossed and HasSlopResolution then
  begin
    StepTouchPendingSlopCross(PressDrags, DragAxisMatches, HorizontalBias, HasAcrossScroll,
      HasVerticalScroll, HasClaimNode, TapFocus, NewMode, CrossFx);
    ModeTag := NewMode;
    Effects := Effects or CrossFx;
  end;
  Effects := Effects or StepTouchSingleMoveTailEffects(ModeTag);
end;

procedure StepTouchOnSingleEnd(var StateTag: Integer; ModeTag: Integer; Cancelled,
  TapFocus: Boolean; out Effects: Integer);
begin
  StateTag := tstIdle;
  Effects := StepTouchSingleEndEffects(ModeTag, Cancelled, TapFocus);
end;

procedure StepTouchOnHoldFired(var ModeTag: Integer; HoldEligible, WasWindowDragPending: Boolean;
  out Effects: Integer);
begin
  Effects := 0;
  if not HoldEligible then Exit;
  ModeTag := tmMenu;
  Effects := StepTouchHoldFiredEffects(True, WasWindowDragPending);
end;

procedure StepTouchStartSingle(var StateTag: Integer);
begin
  StateTag := tstSingle;
end;

function StepTouchSecondDownTransition(var StateTag: Integer; FromPostPinch, PinchEligible,
  HasTargets: Boolean): Integer;
begin
  Result := StepTouchSecondDownEffects(FromPostPinch);
  if not PinchEligible or not HasTargets then Exit;
  if StateTag = tstSingle then
    StateTag := tstTwoFinger
  else if FromPostPinch and (StateTag = tstPostPinch) then
    StateTag := tstTwoFinger;
end;

procedure StepTouchPostPinchEnd(var StateTag: Integer);
begin
  if StateTag = tstPostPinch then
    StateTag := tstIdle;
end;

procedure StepTouchTwoFingerToPostPinch(var StateTag: Integer);
begin
  if StateTag = tstTwoFinger then
    StateTag := tstPostPinch;
end;

function TwoFingerRemainingContact(LiftContactId, FirstId, SecondId: QWord;
  FirstX, FirstY, SecondX, SecondY: Single; out RemainingId: QWord;
  out RemX, RemY: Single): Boolean;
begin
  Result := False;
  if LiftContactId = FirstId then
  begin
    RemainingId := SecondId;
    RemX := SecondX;
    RemY := SecondY;
    Result := True;
  end
  else if LiftContactId = SecondId then
  begin
    RemainingId := FirstId;
    RemX := FirstX;
    RemY := FirstY;
    Result := True;
  end;
end;

procedure TwoFingerGestureInit(var G: TTwoFingerGestureState; FirstId, SecondId: QWord;
  FirstX, FirstY, SecondX, SecondY: Single; HasWheel, HasMagnify, HasRotate: Boolean);
var
  Span: Single;
begin
  G.FirstId := FirstId;
  G.SecondId := SecondId;
  G.FirstX := FirstX;
  G.FirstY := FirstY;
  G.SecondX := SecondX;
  G.SecondY := SecondY;
  G.InitialMidX := TouchMidpointX(FirstX, FirstY, SecondX, SecondY);
  G.InitialMidY := TouchMidpointY(FirstX, FirstY, SecondX, SecondY);
  Span := TouchSpan(FirstX, FirstY, SecondX, SecondY);
  if HasWheel then
    PanChannelArm(G.Pan, G.InitialMidX, G.InitialMidY)
  else
    PanChannelDisable(G.Pan);
  if HasMagnify then
    PinchChannelArm(G.Pinch, Span)
  else
    PinchChannelDisable(G.Pinch);
  if HasRotate then
    RotateChannelArm(G.Rotate, Span, FirstX, FirstY, SecondX, SecondY)
  else
    RotateChannelDisable(G.Rotate);
end;

function StepTouchTwoFingerMoveStep(var G: TTwoFingerGestureState; MoveId: QWord; MoveX,
  MoveY: Single; out EmitMask: Integer; out MagnifyDelta, PanDx, PanDy, RotateDeg: Single): Boolean;
var
  MidX, MidY, Span: Single;
  EmitPanBegan, EmitPanMoved, EmitPinchBegan, EmitPinchMoved: Boolean;
  EmitRotateBegan, EmitRotateMoved: Boolean;
  PinchBegan: Boolean;
  WheelEnabled, MagnifyEnabled, RotateEnabled: Boolean;
begin
  Result := False;
  EmitMask := 0;
  MagnifyDelta := 0.0;
  PanDx := 0.0;
  PanDy := 0.0;
  RotateDeg := 0.0;
  WheelEnabled := G.Pan.Mode <> pchDisabled;
  MagnifyEnabled := G.Pinch.Mode <> pchDisabled;
  RotateEnabled := G.Rotate.Mode <> pchDisabled;
  if not TwoFingerApplyMove(G.FirstId, G.SecondId, MoveId, G.FirstX, G.FirstY, G.SecondX,
    G.SecondY, MoveX, MoveY, MidX, MidY, Span) then
    Exit;
  Result := True;
  if WheelEnabled then
  begin
    PanChannelStep(G.Pan, MidX, MidY, EmitPanBegan, EmitPanMoved, PanDx, PanDy);
    if EmitPanBegan then
      EmitMask := EmitMask or GESTURE_EMIT_WHEEL_BEGAN;
    if EmitPanMoved then
      EmitMask := EmitMask or GESTURE_EMIT_WHEEL_MOVED;
  end;
  if MagnifyEnabled then
  begin
    PinchBegan := PinchChannelStep(G.Pinch, Span, EmitPinchBegan, EmitPinchMoved, MagnifyDelta);
    if PinchBegan and WheelEnabled and (G.Pan.Mode = pchArmed) then
    begin
      PanChannelActivateAtMid(G.Pan, MidX, MidY);
      EmitMask := EmitMask or GESTURE_EMIT_WHEEL_BEGAN or GESTURE_EMIT_WHEEL_BEGAN_PINCH_ARM;
    end;
    if EmitPinchBegan then
      EmitMask := EmitMask or GESTURE_EMIT_MAGNIFY_BEGAN;
    if EmitPinchMoved then
      EmitMask := EmitMask or GESTURE_EMIT_MAGNIFY_MOVED;
  end;
  if RotateEnabled then
  begin
    RotateChannelStep(G.Rotate, Span, G.FirstX, G.FirstY, G.SecondX, G.SecondY,
      EmitRotateBegan, EmitRotateMoved, RotateDeg);
    if EmitRotateBegan then
      EmitMask := EmitMask or GESTURE_EMIT_ROTATE_BEGAN;
    if EmitRotateMoved then
      EmitMask := EmitMask or GESTURE_EMIT_ROTATE_MOVED;
  end;
end;

procedure StepTouchOnTwoFingerEnd(var StateTag: Integer; const G: TTwoFingerGestureState;
  LiftContactId: QWord; out Effects: Integer; out RemainingId: QWord; out RemX, RemY: Single);
begin
  Effects := 0;
  RemainingId := 0;
  RemX := 0.0;
  RemY := 0.0;
  if not TwoFingerRemainingContact(LiftContactId, G.FirstId, G.SecondId, G.FirstX, G.FirstY,
    G.SecondX, G.SecondY, RemainingId, RemX, RemY) then
    Exit;
  Effects := StepTouchTwoFingerEndEffects(G.Pan.Mode = pchActive, G.Pinch.Mode = pchActive,
    G.Rotate.Mode = pchActive);
  StepTouchTwoFingerToPostPinch(StateTag);
end;

function MovesAwayEdge(DX, DY: Single; out Edge: TLuniSwipeEdge): Boolean;
begin
  Result := luni_edge_drag.MovesAwayEdge(DX, DY, Edge);
end;

function InEdgeZone(Edge: TLuniSwipeEdge; BandWidth, ViewportW, ViewportH: Single;
  SafeTop, SafeRight, SafeBottom, SafeLeft, X, Y: Single): Boolean;
begin
  Result := luni_edge_drag.InEdgeZone(Edge, BandWidth, ViewportW, ViewportH,
    SafeTop, SafeRight, SafeBottom, SafeLeft, X, Y);
end;

function MovesAwayEdgeOrd(DX, DY: Single): Integer;
var
  Edge: TLuniSwipeEdge;
begin
  if MovesAwayEdge(DX, DY, Edge) then
    Result := Ord(Edge)
  else
    Result := -1;
end;

function InEdgeZoneOrd(EdgeOrd: Integer; BandWidth, ViewportW, ViewportH: Single;
  SafeTop, SafeRight, SafeBottom, SafeLeft, X, Y: Single): Integer;
begin
  if InEdgeZone(TLuniSwipeEdge(EdgeOrd), BandWidth, ViewportW, ViewportH, SafeTop,
    SafeRight, SafeBottom, SafeLeft, X, Y) then
    Result := 1
  else
    Result := 0;
end;

end.