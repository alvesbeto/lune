unit luni_runtime_growth;

{$mode objfpc}{$H+}

{ GrowTrack frame integration for the runtime growth stack (rune GrowthSpec rows). }

interface

uses
  SysUtils, Math, luni_core_growth, luni_motion_spring;

procedure GrowthRuntimeAdvanceTrack(var T: TGrowTrack; Dt: Double; const Spring: TSpring;
  const Edge: TStreamEdge);

{ Child clip for a growth row: hard bottom inset from streaming feather (`GrowTrack.Mask`). }
function GrowthRowFeatherClipY1(const G: TGrowTrack; Y, H, CY1: Single): Single;

procedure GrowthRowChildClipRect(ClipContent, UseRowGrow: Boolean; const G: TGrowTrack;
  X, Y, W, H, ClipX0, ClipY0, ClipX1, ClipY1: Single;
  out CX0, CY0, CX1, CY1: Single);

implementation

procedure GrowthRuntimeAdvanceTrack(var T: TGrowTrack; Dt: Double; const Spring: TSpring;
  const Edge: TStreamEdge);
var
  Acc: Single;
  Steps: array[0..255] of Single;
  K, N: Integer;
begin
  if Dt <= 0.0 then Exit;
  Acc := Single(Dt);
  N := GrowthSubstepsIterate(Acc, Steps);
  for K := 0 to N - 1 do
    GrowTrackStepBy(T, Steps[K], Spring, Edge, False);
end;

function GrowthRowFeatherClipY1(const G: TGrowTrack; Y, H, CY1: Single): Single;
var
  Feather, Top: Single;
begin
  Result := CY1;
  if not G.Streaming then Exit;
  if (G.H >= G.Target - 0.01) and (G.Mask <= 0.01) then Exit;
  Feather := G.Mask;
  if Feather <= 0.01 then Exit;
  Top := Y + H - Feather;
  if Top < Result then
    Result := Top;
end;

procedure GrowthRowChildClipRect(ClipContent, UseRowGrow: Boolean; const G: TGrowTrack;
  X, Y, W, H, ClipX0, ClipY0, ClipX1, ClipY1: Single;
  out CX0, CY0, CX1, CY1: Single);
begin
  if ClipContent or UseRowGrow then
  begin
    CX0 := Max(ClipX0, X);
    CY0 := Max(ClipY0, Y);
    CX1 := Min(ClipX1, X + W);
    CY1 := Min(ClipY1, Y + H);
    if UseRowGrow then
      CY1 := GrowthRowFeatherClipY1(G, Y, H, CY1);
  end
  else
  begin
    CX0 := ClipX0;
    CY0 := ClipY0;
    CX1 := ClipX1;
    CY1 := ClipY1;
  end;
end;

end.