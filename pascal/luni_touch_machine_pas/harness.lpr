program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  B: Boolean;
  V: Double;
  PinchDelta: Single;
  PanDx, PanDy: Single;
  ModeTag: Integer;
  SelDrag: Boolean;
  FX, FY, SX, SY: Single;
  NodeClaim: Integer;
  RemId: QWord;
  RemX, RemY: Single;
  Mask: Integer;
  PinchCh: TPinchChannel;
  EmitB, EmitM: Boolean;
  St: Integer;
  G: TTwoFingerGestureState;
  RotateDeg: Single;

  procedure AddOkNum(AV: Double);
  begin
    if Abs(AV - Round(AV)) < 1e-9 then
      OutObj.Add('ok', Trunc(Round(AV)))
    else
      OutObj.Add('ok', AV);
  end;
begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, 'usage: harness <cases.jsonl>');
    Halt(2);
  end;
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
          if FnName = 'touch_travel_hypot' then
            AddOkNum(TouchTravelHypot(
              Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]))
          else if FnName = 'touch_midpoint_x' then
            AddOkNum(TouchMidpointX(
              Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]))
          else if FnName = 'touch_midpoint_y' then
            AddOkNum(TouchMidpointY(
              Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]))
          else if FnName = 'touch_span' then
            AddOkNum(TouchSpan(
              Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]))
          else if FnName = 'touch_crosses_slop' then
          begin
            B := TouchCrossesSlop(
              Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]);
            if B then OutObj.Add('ok', 1) else OutObj.Add('ok', 0);
          end
          else if FnName = 'finger_angle_deg' then
            AddOkNum(FingerAngleDeg(
              Args.Floats[0], Args.Floats[1], Args.Floats[2], Args.Floats[3]))
          else if FnName = 'wrap_deg' then
            AddOkNum(WrapDeg(Args.Floats[0]))
          else if FnName = 'mode_hold_eligible' then
          begin
            if ModeHoldEligible(Args.Integers[0]) then OutObj.Add('ok', 1) else OutObj.Add('ok', 0);
          end
          else if FnName = 'mode_pinch_eligible' then
          begin
            if ModePinchEligible(Args.Integers[0]) then OutObj.Add('ok', 1) else OutObj.Add('ok', 0);
          end
          else if FnName = 'luni_touch_slop' then
            AddOkNum(LUNI_TOUCH_SLOP)
          else if FnName = 'luni_span_slop' then
            AddOkNum(LUNI_SPAN_SLOP)
          else if FnName = 'luni_min_span' then
            AddOkNum(LUNI_MIN_SPAN)
          else if FnName = 'touch_pan_vertical_bias' then
          begin
            if TouchPanVerticalBias(Args.Floats[0], Args.Floats[1]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'touch_pan_horizontal_bias' then
          begin
            if TouchPanHorizontalBias(Args.Floats[0], Args.Floats[1]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'moves_away_edge' then
            OutObj.Add('ok', MovesAwayEdgeOrd(Args.Floats[0], Args.Floats[1]))
          else if FnName = 'in_edge_zone' then
            OutObj.Add('ok', InEdgeZoneOrd(Args.Integers[0], Args.Floats[1], Args.Floats[2],
              Args.Floats[3], Args.Floats[4], Args.Floats[5], Args.Floats[6], Args.Floats[7],
              Args.Floats[8], Args.Floats[9]))
          else if FnName = 'runtime_touch_pinch_eligible' then
          begin
            if RuntimeTouchPinchEligible(Args.Integers[0]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'runtime_touch_mode_to_finger' then
            OutObj.Add('ok', RuntimeTouchModeToFingerMode(Args.Integers[0]))
          else if FnName = 'finger_mode_to_runtime_touch' then
            OutObj.Add('ok', FingerModeToRuntimeTouchMode(Args.Integers[0]))
          else if FnName = 'pinch_within_span_slop' then
          begin
            if PinchWithinSpanSlop(Args.Floats[0], Args.Floats[1]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'pinch_first_move_delta' then
          begin
            PinchDelta := 0.0;
            if PinchFirstMoveDelta(Args.Floats[0], Args.Floats[1], PinchDelta) then
              AddOkNum(PinchDelta)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'pinch_active_move_delta' then
            AddOkNum(PinchActiveMoveDelta(Args.Floats[0], Args.Floats[1]))
          else if FnName = 'pan_midpoint_within_pan_slop' then
          begin
            if PanMidpointWithinPanSlop(Args.Floats[0], Args.Floats[1], Args.Floats[2],
              Args.Floats[3]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'pan_slop_subtract_dx' then
          begin
            if PanSlopSubtractMove(Args.Floats[0], Args.Floats[1], Args.Floats[2],
              Args.Floats[3], PanDx, PanDy) then
              AddOkNum(PanDx)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'rotate_twist_within_slop' then
          begin
            if RotateTwistWithinSlop(Args.Floats[0]) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'rotate_excess_past_slop' then
            AddOkNum(RotateExcessPastSlop(Args.Floats[0]))
          else if FnName = 'two_finger_targets_any' then
          begin
            if TwoFingerTargetsAny(Args.Integers[0] <> 0, Args.Integers[1] <> 0,
              Args.Integers[2] <> 0) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'second_down_starts_pinch' then
          begin
            if SecondDownStartsPinch(Args.Integers[0], QWord(Args.Integers[1]),
              QWord(Args.Integers[2]), Args.Integers[3] <> 0, Args.Integers[4] <> 0,
              Args.Integers[5] <> 0) then
              OutObj.Add('ok', 1)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'two_finger_lift_mid_x' then
          begin
            TwoFingerLiftMidpoint(Args.Floats[0], Args.Floats[1], Args.Floats[2],
              Args.Floats[3], Args.Integers[4] <> 0, Args.Floats[5], Args.Floats[6],
              PanDx, PanDy);
            AddOkNum(PanDx);
          end
          else if FnName = 'post_pinch_update_x' then
          begin
            PinchDelta := Args.Floats[4];
            PanDx := Args.Floats[5];
            if PostPinchContactUpdate(QWord(Args.Integers[0]), QWord(Args.Integers[1]),
              Args.Floats[2], Args.Floats[3], PinchDelta, PanDx) then
              AddOkNum(PinchDelta)
            else
              AddOkNum(PinchDelta);
          end
          else if FnName = 'touch_pan_along_delta' then
            AddOkNum(TouchPanAlongDelta(Args.Integers[0] <> 0, Args.Floats[1], Args.Floats[2]))
          else if FnName = 'touch_fling_velocity_at_end' then
            AddOkNum(TouchFlingVelocityAtEnd(Args.Integers[0] <> 0, Args.Integers[1] <> 0,
              Args.Floats[2], Args.Floats[3], Args.Floats[4]))
          else if FnName = 'touch_lift_release_x' then
          begin
            TouchLiftReleasePoint(Args.Integers[0] <> 0, Args.Floats[1], Args.Floats[2],
              Args.Floats[3], Args.Floats[4], PanDx, PanDy);
            AddOkNum(PanDx);
          end
          else if FnName = 'pending_slop_mode' then
          begin
            PendingSlopPickMode(Args.Integers[0] <> 0, Args.Integers[1] <> 0,
              Args.Integers[2] <> 0, Args.Integers[3] <> 0, ModeTag, SelDrag);
            OutObj.Add('ok', ModeTag);
          end
          else if FnName = 'edge_slop_claim_node' then
          begin
            if EdgeSlopClaimNode(Args.Integers[0], Args.Integers[1], Args.Integers[2],
              Args.Integers[3], Args.Floats[4], Args.Floats[5], NodeClaim) then
              OutObj.Add('ok', NodeClaim)
            else
              OutObj.Add('ok', 0);
          end
          else if FnName = 'two_finger_apply_mid_x' then
          begin
            FX := Args.Floats[3];
            FY := Args.Floats[4];
            SX := Args.Floats[5];
            SY := Args.Floats[6];
            if TwoFingerApplyMove(QWord(Args.Integers[0]), QWord(Args.Integers[1]),
              QWord(Args.Integers[2]), FX, FY, SX, SY, Args.Floats[7], Args.Floats[8],
              PanDx, PanDy, PinchDelta) then
              AddOkNum(PanDx);
          end
          else if FnName = 'step_touch_second_down_effects' then
            AddOkNum(StepTouchSecondDownEffects(Args.Integers[0] <> 0))
          else if FnName = 'step_touch_two_finger_end_effects' then
            AddOkNum(StepTouchTwoFingerEndEffects(Args.Integers[0] <> 0, Args.Integers[1] <> 0,
              Args.Integers[2] <> 0))
          else if FnName = 'step_touch_hold_fired_effects' then
            AddOkNum(StepTouchHoldFiredEffects(Args.Integers[0] <> 0, Args.Integers[1] <> 0))
          else if FnName = 'step_touch_hold_fired_mode' then
            AddOkNum(StepTouchHoldFiredMode(Args.Integers[0] <> 0))
          else if FnName = 'step_touch_window_drag_slop_effects' then
            AddOkNum(StepTouchWindowDragSlopEffects(Args.Integers[0] <> 0, Args.Integers[1] <> 0))
          else if FnName = 'step_touch_single_end_base' then
            AddOkNum(StepTouchSingleEndBaseEffects)
          else if FnName = 'step_touch_single_end_effects' then
            AddOkNum(StepTouchSingleEndEffects(Args.Integers[0], Args.Integers[1] <> 0,
              Args.Integers[2] <> 0))
          else if FnName = 'step_touch_pending_edge_slop_effects' then
            AddOkNum(StepTouchPendingEdgeSlopEffects)
          else if FnName = 'step_touch_pending_slop_cross_mode' then
          begin
            StepTouchPendingSlopCross(Args.Integers[0] <> 0, Args.Integers[1] <> 0,
              Args.Integers[2] <> 0, Args.Integers[3] <> 0, Args.Integers[4] <> 0,
              Args.Integers[5] <> 0, Args.Integers[6] <> 0, ModeTag, Mask);
            AddOkNum(ModeTag);
          end
          else if FnName = 'step_touch_pending_slop_cross_effects' then
          begin
            StepTouchPendingSlopCross(Args.Integers[0] <> 0, Args.Integers[1] <> 0,
              Args.Integers[2] <> 0, Args.Integers[3] <> 0, Args.Integers[4] <> 0,
              Args.Integers[5] <> 0, Args.Integers[6] <> 0, ModeTag, Mask);
            AddOkNum(Mask);
          end
          else if FnName = 'step_touch_single_move_tail_effects' then
            AddOkNum(StepTouchSingleMoveTailEffects(Args.Integers[0]))
          else if FnName = 'step_touch_single_move_mode' then
          begin
            ModeTag := Args.Integers[0];
            StepTouchSingleMoveStep(ModeTag, Args.Floats[1], Args.Floats[2], Args.Floats[3],
              Args.Floats[4], Args.Integers[5] <> 0, Args.Integers[6] <> 0, Args.Integers[7] <> 0,
              Args.Integers[8] <> 0, Args.Integers[9] <> 0, Args.Integers[10] <> 0,
              Args.Integers[11] <> 0, Args.Integers[12] <> 0, Args.Integers[13] <> 0, Mask);
            AddOkNum(ModeTag);
          end
          else if FnName = 'step_touch_single_move_effects' then
          begin
            ModeTag := Args.Integers[0];
            StepTouchSingleMoveStep(ModeTag, Args.Floats[1], Args.Floats[2], Args.Floats[3],
              Args.Floats[4], Args.Integers[5] <> 0, Args.Integers[6] <> 0, Args.Integers[7] <> 0,
              Args.Integers[8] <> 0, Args.Integers[9] <> 0, Args.Integers[10] <> 0,
              Args.Integers[11] <> 0, Args.Integers[12] <> 0, Args.Integers[13] <> 0, Mask);
            AddOkNum(Mask);
          end
          else if FnName = 'step_touch_on_single_end_state' then
          begin
            St := Args.Integers[0];
            StepTouchOnSingleEnd(St, Args.Integers[1], Args.Integers[2] <> 0, Args.Integers[3] <> 0,
              Mask);
            AddOkNum(St);
          end
          else if FnName = 'step_touch_on_single_end_effects' then
          begin
            St := Args.Integers[0];
            StepTouchOnSingleEnd(St, Args.Integers[1], Args.Integers[2] <> 0, Args.Integers[3] <> 0,
              Mask);
            AddOkNum(Mask);
          end
          else if FnName = 'step_touch_on_hold_fired_mode' then
          begin
            ModeTag := Args.Integers[0];
            StepTouchOnHoldFired(ModeTag, Args.Integers[1] <> 0, Args.Integers[2] <> 0, Mask);
            AddOkNum(ModeTag);
          end
          else if FnName = 'step_touch_on_hold_fired_effects' then
          begin
            ModeTag := Args.Integers[0];
            StepTouchOnHoldFired(ModeTag, Args.Integers[1] <> 0, Args.Integers[2] <> 0, Mask);
            AddOkNum(Mask);
          end
          else if FnName = 'step_touch_start_single_state' then
          begin
            St := Args.Integers[0];
            StepTouchStartSingle(St);
            AddOkNum(St);
          end
          else if FnName = 'step_touch_second_down_state' then
          begin
            St := Args.Integers[0];
            StepTouchSecondDownTransition(St, Args.Integers[1] <> 0, Args.Integers[2] <> 0,
              Args.Integers[3] <> 0);
            AddOkNum(St);
          end
          else if FnName = 'step_touch_post_pinch_end_state' then
          begin
            St := Args.Integers[0];
            StepTouchPostPinchEnd(St);
            AddOkNum(St);
          end
          else if FnName = 'step_touch_two_finger_to_post_pinch_state' then
          begin
            St := Args.Integers[0];
            StepTouchTwoFingerToPostPinch(St);
            AddOkNum(St);
          end
          else if FnName = 'two_finger_remaining_id' then
          begin
            if TwoFingerRemainingContact(QWord(Args.Integers[0]), QWord(Args.Integers[1]),
              QWord(Args.Integers[2]), Args.Floats[3], Args.Floats[4], Args.Floats[5],
              Args.Floats[6], RemId, RemX, RemY) then
              AddOkNum(RemId)
            else
              OutObj.Add('ok', -1);
          end
          else if FnName = 'pinch_channel_disabled_step' then
          begin
            PinchChannelDisable(PinchCh);
            PinchChannelStep(PinchCh, Args.Floats[0], EmitB, EmitM, PinchDelta);
            if EmitB or EmitM then OutObj.Add('ok', 1) else OutObj.Add('ok', 0);
          end
          else if FnName = 'two_finger_remaining_x' then
          begin
            if TwoFingerRemainingContact(QWord(Args.Integers[0]), QWord(Args.Integers[1]),
              QWord(Args.Integers[2]), Args.Floats[3], Args.Floats[4], Args.Floats[5],
              Args.Floats[6], RemId, RemX, RemY) then
              AddOkNum(RemX)
            else
              OutObj.Add('ok', -1);
          end
          else if FnName = 'step_two_finger_move_emit' then
          begin
            TwoFingerGestureInit(G, QWord(Args.Integers[0]), QWord(Args.Integers[1]),
              Args.Floats[3], Args.Floats[4], Args.Floats[5], Args.Floats[6],
              Args.Integers[9] <> 0, Args.Integers[10] <> 0, Args.Integers[11] <> 0);
            if StepTouchTwoFingerMoveStep(G, QWord(Args.Integers[2]), Args.Floats[7],
              Args.Floats[8], Mask, PinchDelta, PanDx, PanDy, RotateDeg) then
              AddOkNum(Mask)
            else
              OutObj.Add('ok', -1);
          end
          else if FnName = 'step_two_finger_move_magnify_delta' then
          begin
            TwoFingerGestureInit(G, QWord(Args.Integers[0]), QWord(Args.Integers[1]),
              Args.Floats[3], Args.Floats[4], Args.Floats[5], Args.Floats[6],
              Args.Integers[9] <> 0, Args.Integers[10] <> 0, Args.Integers[11] <> 0);
            if StepTouchTwoFingerMoveStep(G, QWord(Args.Integers[2]), Args.Floats[7],
              Args.Floats[8], Mask, PinchDelta, PanDx, PanDy, RotateDeg) then
              AddOkNum(PinchDelta)
            else
              OutObj.Add('ok', -1);
          end
          else if FnName = 'step_two_finger_end_after_pinch_state' then
          begin
            TwoFingerGestureInit(G, 1, 2, 100.0, 150.0, 200.0, 150.0, False, True, False);
            StepTouchTwoFingerMoveStep(G, 2, 226.0, 150.0, Mask, PinchDelta, PanDx, PanDy,
              RotateDeg);
            St := tstTwoFinger;
            StepTouchOnTwoFingerEnd(St, G, 2, Mask, RemId, RemX, RemY);
            AddOkNum(St);
          end
          else if FnName = 'step_two_finger_end_after_pinch_effects' then
          begin
            TwoFingerGestureInit(G, 1, 2, 100.0, 150.0, 200.0, 150.0, False, True, False);
            StepTouchTwoFingerMoveStep(G, 2, 226.0, 150.0, Mask, PinchDelta, PanDx, PanDy,
              RotateDeg);
            St := tstTwoFinger;
            StepTouchOnTwoFingerEnd(St, G, 2, Mask, RemId, RemX, RemY);
            AddOkNum(Mask);
          end
          else if FnName = 'step_two_finger_end_after_pinch_rem_id' then
          begin
            TwoFingerGestureInit(G, 1, 2, 100.0, 150.0, 200.0, 150.0, False, True, False);
            StepTouchTwoFingerMoveStep(G, 2, 226.0, 150.0, Mask, PinchDelta, PanDx, PanDy,
              RotateDeg);
            St := tstTwoFinger;
            StepTouchOnTwoFingerEnd(St, G, 2, Mask, RemId, RemX, RemY);
            AddOkNum(RemId);
          end
          else
            raise Exception.Create('unknown fn: ' + FnName);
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