unit luni_touch_claim;

{$mode objfpc}{$H+}

{ Pure subset of `pointer/claim.rs` `touch_drag_claim` for touch slop `ClaimDrag`. }

interface

function NodeIsProperAncestor(AncestorIdx, DescIdx: Integer;
  const ParentIdx: array of Integer): Boolean;

function TouchDragClaimResolve(PressedIdx: Integer; Horizontal: Boolean;
  SameAxisScrollIdx: Integer; const ParentIdx: array of Integer;
  const HasOnDrag, ClaimsHoriz, ClaimsVert, Disabled: array of Boolean;
  NodeCount: Integer): Integer;

implementation

function NodeIsProperAncestor(AncestorIdx, DescIdx: Integer;
  const ParentIdx: array of Integer): Boolean;
var
  C: Integer;
begin
  Result := False;
  if DescIdx < 0 then
    Exit;
  C := ParentIdx[DescIdx];
  while (C >= 0) and (C < Length(ParentIdx)) do
  begin
    if C = AncestorIdx then
      Exit(True);
    C := ParentIdx[C];
  end;
end;

function TouchDragClaimResolve(PressedIdx: Integer; Horizontal: Boolean;
  SameAxisScrollIdx: Integer; const ParentIdx: array of Integer;
  const HasOnDrag, ClaimsHoriz, ClaimsVert, Disabled: array of Boolean;
  NodeCount: Integer): Integer;
var
  P: Integer;
  InnerScrollWins: Boolean;
begin
  Result := -1;
  if (PressedIdx < 0) or (PressedIdx >= NodeCount) then
    Exit;
  if HasOnDrag[PressedIdx] then
    Exit;
  P := ParentIdx[PressedIdx];
  while (P >= 0) and (P < NodeCount) do
  begin
    if not Disabled[P] then
    begin
      if Horizontal and ClaimsHoriz[P] and HasOnDrag[P] then
      begin
        InnerScrollWins := (SameAxisScrollIdx >= 0) and (SameAxisScrollIdx < NodeCount) and
          (P <> SameAxisScrollIdx) and
          NodeIsProperAncestor(P, SameAxisScrollIdx, ParentIdx);
        if not InnerScrollWins then
          Exit(P);
        Exit(-1);
      end;
      if (not Horizontal) and ClaimsVert[P] and HasOnDrag[P] then
      begin
        InnerScrollWins := (SameAxisScrollIdx >= 0) and (SameAxisScrollIdx < NodeCount) and
          (P <> SameAxisScrollIdx) and
          NodeIsProperAncestor(P, SameAxisScrollIdx, ParentIdx);
        if not InnerScrollWins then
          Exit(P);
        Exit(-1);
      end;
    end;
    P := ParentIdx[P];
  end;
end;

end.