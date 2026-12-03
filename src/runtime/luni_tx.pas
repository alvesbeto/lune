unit luni_tx;

{$mode objfpc}{$H+}

{ Minimal transaction + drag context for Luni handlers (subset of crates/rune El::Tx and Drag).
  Handlers mutate app state and call TxInstant / TxAnimated / TxLiveOnly; the runtime reads Commit
  when finishing the input event. }

interface

uses
  luni_motion_spring;

type
  TLuniPointerButton = (
    pbPrimary,
    pbSecondary,
    pbMiddle,
    pbBack,
    pbForward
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
  end;

procedure TxReset(var Tx: TLuniTx; PressX, PressY: Single; Button: TLuniPointerButton);
procedure TxInstant(var Tx: TLuniTx);
procedure TxAnimated(var Tx: TLuniTx);
procedure TxSettle(var Tx: TLuniTx);
procedure TxLiveOnly(var Tx: TLuniTx);
procedure TxSetMotion(var Tx: TLuniTx; const S: TSpring);
function TxSnaps(const Tx: TLuniTx): Boolean;
procedure MergeCommit(var Base: TLuniCommitKind; const One: TLuniCommitKind);

implementation

procedure TxReset(var Tx: TLuniTx; PressX, PressY: Single; Button: TLuniPointerButton);
begin
  Tx.PressX := PressX;
  Tx.PressY := PressY;
  Tx.Button := Button;
  Tx.Commit := lckAnimate;
  Tx.LiveOnly := False;
  Tx.HasMotionSpring := False;
  Tx.MotionSpring := SpringNone;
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