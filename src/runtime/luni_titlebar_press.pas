unit luni_titlebar_press;

{$mode objfpc}{$H+}

{ Pure titlebar press pairing from crates/rune/src/runtime/input/titlebar.rs. }

interface

const
  LUNI_TITLEBAR_CLICK_SLOP = 4.0;
  LUNI_TITLEBAR_DRAG_THRESHOLD = 8.0;
  LUNI_TITLEBAR_DOUBLE_CLICK_INTERVAL = 0.3;

  ttpRest = 0;
  ttpHolding = 1;
  ttpArmed = 2;

function TitlebarPressFollows(ThenAt: Double; WasX, WasY: Single; NowAt: Double;
  NowX, NowY: Single; Interval: Double): Boolean;
function TitlebarPastDragThreshold(OriginX, OriginY, PointX, PointY: Single): Boolean;

procedure TitlebarPressRegion(var PressTag: Integer; var PairAt: Double;
  var PairX, PairY: Single; NowAt: Double; NowX, NowY: Single; Interval: Double;
  DeferDrag: Boolean; out RequestDrag, RequestDouble: Boolean);
procedure TitlebarPressMovePointer(PressTag: Integer; PairX, PairY, PointX, PointY: Single;
  out RequestDrag: Boolean);
procedure TitlebarPressReleasePrimary(var PressTag: Integer);
procedure TitlebarPressClear(var PressTag: Integer);
function TitlebarDeferMouseDrag: Boolean;

implementation

uses
  SysUtils;

function TitlebarPressFollows(ThenAt: Double; WasX, WasY: Single; NowAt: Double;
  NowX, NowY: Single; Interval: Double): Boolean;
begin
  Result := (NowAt - ThenAt <= Interval) and
    (Abs(NowX - WasX) <= LUNI_TITLEBAR_CLICK_SLOP) and
    (Abs(NowY - WasY) <= LUNI_TITLEBAR_CLICK_SLOP);
end;

function TitlebarPastDragThreshold(OriginX, OriginY, PointX, PointY: Single): Boolean;
begin
  Result := (Abs(PointX - OriginX) >= LUNI_TITLEBAR_DRAG_THRESHOLD) or
    (Abs(PointY - OriginY) >= LUNI_TITLEBAR_DRAG_THRESHOLD);
end;

procedure TitlebarPressRegion(var PressTag: Integer; var PairAt: Double;
  var PairX, PairY: Single; NowAt: Double; NowX, NowY: Single; Interval: Double;
  DeferDrag: Boolean; out RequestDrag, RequestDouble: Boolean);
var
  IsDouble: Boolean;
begin
  RequestDrag := False;
  RequestDouble := False;
  IsDouble := ((PressTag = ttpArmed) or (PressTag = ttpHolding)) and
    TitlebarPressFollows(PairAt, PairX, PairY, NowAt, NowX, NowY, Interval);
  if IsDouble then
  begin
    PressTag := ttpRest;
    RequestDouble := True;
    Exit;
  end;
  PairAt := NowAt;
  PairX := NowX;
  PairY := NowY;
  if DeferDrag then
    PressTag := ttpHolding
  else
  begin
    PressTag := ttpArmed;
    RequestDrag := True;
  end;
end;

procedure TitlebarPressMovePointer(PressTag: Integer; PairX, PairY, PointX, PointY: Single;
  out RequestDrag: Boolean);
begin
  RequestDrag := False;
  if PressTag <> ttpHolding then Exit;
  if not TitlebarPastDragThreshold(PairX, PairY, PointX, PointY) then Exit;
  RequestDrag := True;
end;

procedure TitlebarPressReleasePrimary(var PressTag: Integer);
begin
  if PressTag = ttpHolding then
    PressTag := ttpArmed;
end;

procedure TitlebarPressClear(var PressTag: Integer);
begin
  PressTag := ttpRest;
end;

function TitlebarDeferMouseDrag: Boolean;
begin
  {$IFDEF UNIX}
  {$IFDEF DARWIN}
  Result := False;
  {$ELSE}
  Result := True;
  {$ENDIF}
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

end.