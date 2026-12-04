unit luni_virtual_window;

{$mode objfpc}{$H+}

{ Fixed-height virtual row window + overscan clamps (`el/virtual_list.rs`). }

interface

const
  LUNI_VIRTUAL_OVERSCAN_VP = 2.0;
  LUNI_VIRTUAL_EDGE_VP = 1.75;
  LUNI_MAX_OVERSCAN_VP = 8.0;

function ClampVirtualOverscan(Overscan, Edge: Single; out ClampedOverscan,
  ClampedEdge: Single): Boolean;

procedure VirtualRowsMountedRange(ScrollOffset, ViewportSize, Estimate: Single; Count: Integer;
  OverscanVp: Single; out StartRow, EndRow: Integer); overload;

procedure VirtualRowsMountedRange(ScrollOffset, ViewportSize, Estimate: Single; Count: Integer;
  out StartRow, EndRow: Integer); overload;

function VirtualRowsBeforeHeight(StartRow: Integer; Estimate: Single): Single;

function VirtualRowsAfterHeight(EndRow, Count: Integer; Estimate: Single): Single;

function VirtualRowsTotalHeight(Count: Integer; Estimate: Single): Single;

implementation

uses
  Math;

function ClampVirtualOverscan(Overscan, Edge: Single; out ClampedOverscan,
  ClampedEdge: Single): Boolean;
var
  MaxEdge: Single;
begin
  Result := False;
  if IsNan(Overscan) or IsNan(Edge) or IsInfinite(Overscan) or IsInfinite(Edge) then
    Exit;
  if Overscan <= 0.0 then
    ClampedOverscan := 0.0
  else if Overscan > LUNI_MAX_OVERSCAN_VP then
    ClampedOverscan := LUNI_MAX_OVERSCAN_VP
  else
    ClampedOverscan := Overscan;
  if ClampedOverscan = 0.0 then
    ClampedEdge := 0.0
  else
  begin
    MaxEdge := (ClampedOverscan - 0.05);
    if MaxEdge > ClampedOverscan * 0.95 then
      MaxEdge := ClampedOverscan * 0.95;
    if MaxEdge < 0.0 then
      MaxEdge := 0.0;
    if Edge <= 0.0 then
      ClampedEdge := 0.0
    else if Edge > MaxEdge then
      ClampedEdge := MaxEdge
    else
      ClampedEdge := Edge;
  end;
  Result := True;
end;

procedure VirtualRowsMountedRange(ScrollOffset, ViewportSize, Estimate: Single; Count: Integer;
  OverscanVp: Single; out StartRow, EndRow: Integer);
var
  Lo, Hi, OverscanPx, OV: Single;
begin
  StartRow := 0;
  EndRow := 0;
  if Count <= 0 then
    Exit;
  if Estimate < 1.0 then
    Estimate := 1.0;
  if ViewportSize < 1.0 then
    ViewportSize := 1.0;
  if ScrollOffset < 0.0 then
    ScrollOffset := 0.0;
  OV := OverscanVp;
  if (OV <= 0.0) or IsNan(OV) or IsInfinite(OV) then
    OV := LUNI_VIRTUAL_OVERSCAN_VP
  else if OV > LUNI_MAX_OVERSCAN_VP then
    OV := LUNI_MAX_OVERSCAN_VP;
  OverscanPx := ViewportSize * OV;
  Lo := ScrollOffset - OverscanPx;
  Hi := ScrollOffset + ViewportSize + OverscanPx;
  StartRow := Trunc(Lo / Estimate);
  if StartRow < 0 then
    StartRow := 0;
  EndRow := Ceil(Hi / Estimate);
  if EndRow > Count then
    EndRow := Count;
  if EndRow < StartRow then
    EndRow := StartRow;
  if (EndRow = StartRow) and (EndRow < Count) then
    EndRow := StartRow + 1;
end;

procedure VirtualRowsMountedRange(ScrollOffset, ViewportSize, Estimate: Single; Count: Integer;
  out StartRow, EndRow: Integer);
begin
  VirtualRowsMountedRange(ScrollOffset, ViewportSize, Estimate, Count, LUNI_VIRTUAL_OVERSCAN_VP,
    StartRow, EndRow);
end;

function VirtualRowsBeforeHeight(StartRow: Integer; Estimate: Single): Single;
begin
  if StartRow <= 0 then
    Exit(0.0);
  if Estimate < 1.0 then
    Estimate := 1.0;
  Result := StartRow * Estimate;
end;

function VirtualRowsAfterHeight(EndRow, Count: Integer; Estimate: Single): Single;
var
  Rem: Integer;
begin
  if Estimate < 1.0 then
    Estimate := 1.0;
  Rem := Count - EndRow;
  if Rem <= 0 then
    Exit(0.0);
  Result := Rem * Estimate;
end;

function VirtualRowsTotalHeight(Count: Integer; Estimate: Single): Single;
begin
  if Count <= 0 then
    Exit(0.0);
  if Estimate < 1.0 then
    Estimate := 1.0;
  Result := Count * Estimate;
end;

end.