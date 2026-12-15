unit port;

{$mode objfpc}{$H+}

{ Port of CellKey pack/unpack + key helpers from tracked/slab.rs / tracked.rs. }

interface

const
  TRACKED_DEAD = QWord(1) shl 63;

type
  TCellKey = record
    Slot, Generation: LongWord;
  end;

function PackCellKey(const K: TCellKey): QWord;
function UnpackCellKey(Encoded: QWord): TCellKey;
function KeySlot(PackedKey: QWord): LongWord;
function KeyVersion(VersionSnap: QWord): QWord;
function KeyVersionStripDeadBit: QWord;

implementation

function PackCellKey(const K: TCellKey): QWord;
begin
  Result := (QWord(K.Slot) shl 32) or QWord(K.Generation);
end;

function UnpackCellKey(Encoded: QWord): TCellKey;
begin
  Result.Slot := LongWord(Encoded shr 32);
  Result.Generation := LongWord(Encoded and $FFFFFFFF);
end;

function KeySlot(PackedKey: QWord): LongWord;
begin
  Result := UnpackCellKey(PackedKey).Slot;
end;

function KeyVersion(VersionSnap: QWord): QWord;
begin
  Result := VersionSnap and not TRACKED_DEAD;
end;

function KeyVersionStripDeadBit: QWord;
begin
  Result := KeyVersion(TRACKED_DEAD or 1);
end;

end.