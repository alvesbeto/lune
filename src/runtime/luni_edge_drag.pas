unit luni_edge_drag;

{$mode objfpc}{$H+}

{ Pure edge-swipe helpers from crates/rune/src/runtime/input/edge_drag.rs. }

interface

type
  TLuniSwipeEdge = (
    seLeft,
    seRight,
    seTop,
    seBottom
  );

function SwipeEdgeIndex(Edge: TLuniSwipeEdge): Integer;
{ Returns True when (dx, dy) crosses a ±45° inward cone away from one window edge. }
function MovesAwayEdge(DX, DY: Single; out Edge: TLuniSwipeEdge): Boolean;
function InEdgeZone(Edge: TLuniSwipeEdge; BandWidth, ViewportW, ViewportH: Single;
  SafeTop, SafeRight, SafeBottom, SafeLeft, X, Y: Single): Boolean;

implementation

function SwipeEdgeIndex(Edge: TLuniSwipeEdge): Integer;
begin
  Result := Ord(Edge);
end;

function MovesAwayEdge(DX, DY: Single; out Edge: TLuniSwipeEdge): Boolean;
begin
  Result := False;
  if DX > Abs(DY) then
  begin
    Edge := seLeft;
    Exit(True);
  end;
  if -DX > Abs(DY) then
  begin
    Edge := seRight;
    Exit(True);
  end;
  if DY > Abs(DX) then
  begin
    Edge := seTop;
    Exit(True);
  end;
  if -DY > Abs(DX) then
  begin
    Edge := seBottom;
    Exit(True);
  end;
end;

function InEdgeZone(Edge: TLuniSwipeEdge; BandWidth, ViewportW, ViewportH: Single;
  SafeTop, SafeRight, SafeBottom, SafeLeft, X, Y: Single): Boolean;
begin
  case Edge of
    seLeft:
      Result := X <= SafeLeft + BandWidth;
    seRight:
      Result := X >= ViewportW - SafeRight - BandWidth;
    seTop:
      Result := Y <= SafeTop + BandWidth;
    seBottom:
      Result := Y >= ViewportH - SafeBottom - BandWidth;
  end;
end;

end.