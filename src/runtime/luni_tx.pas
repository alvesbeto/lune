unit luni_tx;

{$mode objfpc}{$H+}

{ Minimal transaction + drag context for Luni handlers (subset of crates/rune El::Tx and Drag).
  Handlers mutate app state and call TxInstant / TxAnimated / TxLiveOnly; the runtime reads Commit
  when finishing the input event. }

interface

  uses
  luni_motion_spring, luni_edge_drag;

const
  LUNI_TX_MAX_CHAINED_KEYS = 8;
  { Mirrors runtime::frame::drain::MAX_POLL_ROUNDS (1 initial + 4 follow-ups). }
  LUNI_MAX_KEY_CHAIN_ROUNDS = 5;

type
  TLuniKeyCode = (
    lkUnknown,
    lkEscape,
    lkReturn,
    lkTab,
    lkBackspace,
    lkDelete,
    lkLeft,
    lkRight,
    lkUp,
    lkDown,
    lkHome,
    lkEnd,
    lkPageUp,
    lkPageDown,
    lkSpace,
    lkChar
  );

  TLuniKeyEvent = record
    Code: TLuniKeyCode;
    Text: string;
    Shift: Boolean;
    Ctrl: Boolean;
    Alt: Boolean;
    KeyRepeat: Boolean;
  end;

  TLuniPointerButton = (
    pbPrimary,
    pbSecondary,
    pbMiddle,
    pbBack,
    pbForward
  );

  { Mirrors winit / Rune TouchPhase for native touch routing. }
  TLuniTouchPhase = (
    tpStarted,
    tpMoved,
    tpEnded,
    tpCancelled
  );

  TLuniDragPhase = (
    dpDown,
    dpMove,
    dpUp
  );

  { Mirrors rune_motion commit intent at coarse granularity (Tx::instant / animated / settle). }
  TLuniCommitKind = (
    lckAnimate,
    lckInstant,
    lckSettle
  );

  TLuniTx = record
    PressX: Single;
    PressY: Single;
    Button: TLuniPointerButton;
    Commit: TLuniCommitKind;
    LiveOnly: Boolean;
    MotionSpring: TSpring;
    HasMotionSpring: Boolean;
    { Mirrors Rune Tx::focus — stable id form (k:field), applied by runtime after handlers. }
    HasFocusKey: Boolean;
    FocusStableId: string;
    ChainedKeyCount: Integer;
    ChainedKeys: array[0..LUNI_TX_MAX_CHAINED_KEYS - 1] of TLuniKeyEvent;
    HasCopyText: Boolean;
    CopyText: string;
    HasWindowTitle: Boolean;
    WindowTitle: string;
    UrgentFrame: Boolean;
    HasTrackpadScrollMultiplier: Boolean;
    TrackpadScrollMultiplier: Single;
  end;

  { Subset of crates/rune::PointerEvent for local pointer/secondary handlers. }
  TLuniPointerEvent = record
    X: Single;
    Y: Single;
    W: Single;
    H: Single;
    WindowX: Single;
    WindowY: Single;
    Pressing: Boolean;
  end;

  { Subset of crates/rune::Drag for on_drag handlers. }
  TLuniDrag = record
    Phase: TLuniDragPhase;
    X: Single;
    Y: Single;
    W: Single;
    H: Single;
    StartX: Single;
    StartY: Single;
    Dx: Single;
    Dy: Single;
    Data: Single;
    Clicks: LongWord;
    Cancelled: Boolean;
    Escaped: Boolean;
    HasEdge: Boolean;
    Edge: TLuniSwipeEdge;
  end;

procedure TxReset(var Tx: TLuniTx; PressX, PressY: Single; Button: TLuniPointerButton);
{ Bit mask for opted-in non-primary buttons (Rune PointerButton::bit). Primary is never a bit. }
function LuniPointerButtonBit(Button: TLuniPointerButton): Word;
procedure TxInstant(var Tx: TLuniTx);
procedure TxAnimated(var Tx: TLuniTx);
procedure TxSettle(var Tx: TLuniTx);
procedure TxLiveOnly(var Tx: TLuniTx);
procedure TxSetMotion(var Tx: TLuniTx; const S: TSpring);
procedure TxFocusKey(var Tx: TLuniTx; const Key: string);
procedure TxSendKey(var Tx: TLuniTx; const Ev: TLuniKeyEvent);
procedure TxCopy(var Tx: TLuniTx; const Text: string);
procedure TxSetTitle(var Tx: TLuniTx; const Title: string);
procedure TxRequestUrgentFrame(var Tx: TLuniTx);
procedure TxSetTrackpadScrollMultiplier(var Tx: TLuniTx; Multiplier: Single);
function TxSnaps(const Tx: TLuniTx): Boolean;
procedure MergeCommit(var Base: TLuniCommitKind; const One: TLuniCommitKind);

implementation

function LuniPointerButtonBit(Button: TLuniPointerButton): Word;
begin
  case Button of
    pbMiddle: Result := 1;
    pbBack: Result := 2;
    pbForward: Result := 4;
    pbSecondary: Result := 16;
  else
    Result := 0;
  end;
end;

procedure TxReset(var Tx: TLuniTx; PressX, PressY: Single; Button: TLuniPointerButton);
begin
  Tx.PressX := PressX;
  Tx.PressY := PressY;
  Tx.Button := Button;
  Tx.Commit := lckAnimate;
  Tx.LiveOnly := False;
  Tx.HasMotionSpring := False;
  Tx.MotionSpring := SpringNone;
  Tx.HasFocusKey := False;
  Tx.FocusStableId := '';
  Tx.ChainedKeyCount := 0;
  Tx.HasCopyText := False;
  Tx.CopyText := '';
  Tx.HasWindowTitle := False;
  Tx.WindowTitle := '';
  Tx.UrgentFrame := False;
  Tx.HasTrackpadScrollMultiplier := False;
  Tx.TrackpadScrollMultiplier := 1.0;
end;

procedure TxCopy(var Tx: TLuniTx; const Text: string);
begin
  Tx.HasCopyText := True;
  Tx.CopyText := Text;
end;

procedure TxSetTitle(var Tx: TLuniTx; const Title: string);
begin
  Tx.HasWindowTitle := True;
  Tx.WindowTitle := Title;
end;

procedure TxSetTrackpadScrollMultiplier(var Tx: TLuniTx; Multiplier: Single);
begin
  Tx.HasTrackpadScrollMultiplier := True;
  Tx.TrackpadScrollMultiplier := Multiplier;
end;

procedure TxRequestUrgentFrame(var Tx: TLuniTx);
begin
  Tx.UrgentFrame := True;
end;

procedure TxSendKey(var Tx: TLuniTx; const Ev: TLuniKeyEvent);
begin
  if Tx.ChainedKeyCount >= LUNI_TX_MAX_CHAINED_KEYS then Exit;
  Tx.ChainedKeys[Tx.ChainedKeyCount] := Ev;
  Inc(Tx.ChainedKeyCount);
end;

procedure TxFocusKey(var Tx: TLuniTx; const Key: string);
begin
  Tx.HasFocusKey := True;
  if Key = '' then
    Tx.FocusStableId := ''
  else
    Tx.FocusStableId := 'k:' + Key;
end;

procedure TxInstant(var Tx: TLuniTx);
begin
  if Tx.Commit = lckSettle then Exit;
  Tx.Commit := lckInstant;
end;

procedure TxAnimated(var Tx: TLuniTx);
begin
  if Tx.Commit = lckSettle then Exit;
  Tx.Commit := lckAnimate;
end;

procedure TxSettle(var Tx: TLuniTx);
begin
  Tx.Commit := lckSettle;
end;

procedure TxLiveOnly(var Tx: TLuniTx);
begin
  Tx.LiveOnly := True;
end;

procedure TxSetMotion(var Tx: TLuniTx; const S: TSpring);
begin
  Tx.MotionSpring := S;
  Tx.HasMotionSpring := True;
end;

function TxSnaps(const Tx: TLuniTx): Boolean;
begin
  Result := Tx.Commit in [lckInstant, lckSettle];
end;

procedure MergeCommit(var Base: TLuniCommitKind; const One: TLuniCommitKind);
begin
  case One of
    lckSettle: Base := lckSettle;
    lckInstant:
      if Base <> lckSettle then Base := lckInstant;
    lckAnimate:
      ; { keep Base }
  end;
end;

end.