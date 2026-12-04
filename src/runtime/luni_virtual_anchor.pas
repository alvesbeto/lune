unit luni_virtual_anchor;

{$mode objfpc}{$H+}

{ Scroll compensation when virtual list content grows above the reader (`virtual_list::anchor_delta`). }

interface

function VirtualAnchorDelta(KeyFound: Boolean; PadStart, ItemOffset, AnchorOldY: Single): Single;

function VirtualScrollOffsetAfterPrepend(CurrentOffset, PrependHeight, MaxOffset: Single): Single;

implementation

function VirtualAnchorDelta(KeyFound: Boolean; PadStart, ItemOffset, AnchorOldY: Single): Single;
begin
  if not KeyFound then
    Exit(0.0);
  Result := PadStart + ItemOffset - AnchorOldY;
end;

function VirtualScrollOffsetAfterPrepend(CurrentOffset, PrependHeight, MaxOffset: Single): Single;
begin
  if PrependHeight <= 0.0 then
    Exit(CurrentOffset);
  Result := CurrentOffset + PrependHeight;
  if Result > MaxOffset then
    Result := MaxOffset;
end;

end.