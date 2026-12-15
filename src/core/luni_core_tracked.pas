unit luni_core_tracked;

{$mode objfpc}{$H+}

{ Fine-grained cell version tracking and region dependency recording for Luni
  (ported from crates/rune-core/src/tracked.rs and latest.rs). Zero LCL dependencies. }

interface

uses
  SysUtils;

const
  LUNI_TRACKED_DEAD = QWord(1) shl 63;

type
  TCellKey = record
    Slot, Generation: LongWord;
  end;

function PackCellKey(const K: TCellKey): QWord;
function UnpackCellKey(Encoded: QWord): TCellKey;
function TrackedKeySlot(EncodedKey: QWord): LongWord;
function TrackedKeyVersion(VersionSnap: QWord): QWord;

type
  TTrackedCellRead = record
    CellId: LongWord;
    Version: QWord;
  end;

  TRegionDeps = array of TTrackedCellRead;

  TTrackedCell = record
    Id: LongWord;
    Version: QWord;
  end;

  TTrackedFloat = record
    Cell: TTrackedCell;
    Value: Single;
  end;

  TTrackedInt = record
    Cell: TTrackedCell;
    Value: Int64;
  end;

  TTrackedBool = record
    Cell: TTrackedCell;
    Value: Boolean;
  end;

  TTrackedStr = record
    Cell: TTrackedCell;
    Value: string;
  end;

  { Latest / generational slot storing revision stamps for async polling / memoization }
  TLatestStamp = record
    Version: QWord;
    ValueStr: string;
  end;

function TrackedCellNew: TTrackedCell;
procedure TrackedTouch(var Cell: TTrackedCell);
procedure TrackedReadRecord(const Cell: TTrackedCell);

procedure BeginRegionRecord;
function EndRegionRecord: TRegionDeps;
function RegionDepsUnchanged(const Deps: TRegionDeps): Boolean;

function TrackedFloatNew(V: Single): TTrackedFloat;
function TrackedFloatGet(const T: TTrackedFloat): Single;
procedure TrackedFloatSet(var T: TTrackedFloat; V: Single);

function TrackedIntNew(V: Int64): TTrackedInt;
function TrackedIntGet(const T: TTrackedInt): Int64;
procedure TrackedIntSet(var T: TTrackedInt; V: Int64);

function TrackedBoolNew(V: Boolean): TTrackedBool;
function TrackedBoolGet(const T: TTrackedBool): Boolean;
procedure TrackedBoolSet(var T: TTrackedBool; V: Boolean);

function TrackedStrNew(const V: string): TTrackedStr;
function TrackedStrGet(const T: TTrackedStr): string;
procedure TrackedStrSet(var T: TTrackedStr; const V: string);

function LatestNew(const InitialVal: string = ''): TLatestStamp;
procedure LatestPublish(var L: TLatestStamp; const NewVal: string);
function LatestPoll(const L: TLatestStamp; var SeenVersion: QWord; out OutVal: string): Boolean;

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

function TrackedKeySlot(EncodedKey: QWord): LongWord;
begin
  Result := UnpackCellKey(EncodedKey).Slot;
end;

function TrackedKeyVersion(VersionSnap: QWord): QWord;
begin
  Result := VersionSnap and not LUNI_TRACKED_DEAD;
end;

var
  GNextCellId: LongWord = 1;
  GCellVersions: array of QWord;
  GRecordingDepth: Integer = 0;
  GReadStack: array of TRegionDeps;

function TrackedCellNew: TTrackedCell;
begin
  Result.Id := GNextCellId;
  Inc(GNextCellId);
  if Integer(Result.Id) >= Length(GCellVersions) then
    SetLength(GCellVersions, Result.Id + 64);
  GCellVersions[Result.Id] := 0;
  Result.Version := 0;
end;

procedure TrackedTouch(var Cell: TTrackedCell);
begin
  if Cell.Id = 0 then
    Cell := TrackedCellNew;
  Inc(Cell.Version);
  if Integer(Cell.Id) >= Length(GCellVersions) then
    SetLength(GCellVersions, Cell.Id + 64);
  GCellVersions[Cell.Id] := Cell.Version;
end;

procedure TrackedReadRecord(const Cell: TTrackedCell);
var
  TopIdx, I, N: Integer;
begin
  if (GRecordingDepth <= 0) or (Cell.Id = 0) then Exit;
  TopIdx := GRecordingDepth - 1;
  for I := 0 to High(GReadStack[TopIdx]) do
    if GReadStack[TopIdx][I].CellId = Cell.Id then Exit;
  N := Length(GReadStack[TopIdx]);
  SetLength(GReadStack[TopIdx], N + 1);
  GReadStack[TopIdx][N].CellId := Cell.Id;
  GReadStack[TopIdx][N].Version := Cell.Version;
end;

procedure BeginRegionRecord;
begin
  Inc(GRecordingDepth);
  if Length(GReadStack) < GRecordingDepth then
    SetLength(GReadStack, GRecordingDepth);
  SetLength(GReadStack[GRecordingDepth - 1], 0);
end;

function EndRegionRecord: TRegionDeps;
var
  TopIdx, I: Integer;
begin
  if GRecordingDepth <= 0 then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  TopIdx := GRecordingDepth - 1;
  SetLength(Result, Length(GReadStack[TopIdx]));
  for I := 0 to High(GReadStack[TopIdx]) do
    Result[I] := GReadStack[TopIdx][I];
  SetLength(GReadStack[TopIdx], 0);
  Dec(GRecordingDepth);
end;

function RegionDepsUnchanged(const Deps: TRegionDeps): Boolean;
var
  I: Integer;
  Id: LongWord;
begin
  for I := 0 to High(Deps) do
  begin
    Id := Deps[I].CellId;
    if Integer(Id) >= Length(GCellVersions) then Exit(False);
    if GCellVersions[Id] <> Deps[I].Version then Exit(False);
  end;
  Result := True;
end;

function TrackedFloatNew(V: Single): TTrackedFloat;
begin
  Result.Cell := TrackedCellNew;
  Result.Value := V;
end;

function TrackedFloatGet(const T: TTrackedFloat): Single;
begin
  TrackedReadRecord(T.Cell);
  Result := T.Value;
end;

procedure TrackedFloatSet(var T: TTrackedFloat; V: Single);
begin
  T.Value := V;
  TrackedTouch(T.Cell);
end;

function TrackedIntNew(V: Int64): TTrackedInt;
begin
  Result.Cell := TrackedCellNew;
  Result.Value := V;
end;

function TrackedIntGet(const T: TTrackedInt): Int64;
begin
  TrackedReadRecord(T.Cell);
  Result := T.Value;
end;

procedure TrackedIntSet(var T: TTrackedInt; V: Int64);
begin
  T.Value := V;
  TrackedTouch(T.Cell);
end;

function TrackedBoolNew(V: Boolean): TTrackedBool;
begin
  Result.Cell := TrackedCellNew;
  Result.Value := V;
end;

function TrackedBoolGet(const T: TTrackedBool): Boolean;
begin
  TrackedReadRecord(T.Cell);
  Result := T.Value;
end;

procedure TrackedBoolSet(var T: TTrackedBool; V: Boolean);
begin
  T.Value := V;
  TrackedTouch(T.Cell);
end;

function TrackedStrNew(const V: string): TTrackedStr;
begin
  Result.Cell := TrackedCellNew;
  Result.Value := V;
end;

function TrackedStrGet(const T: TTrackedStr): string;
begin
  TrackedReadRecord(T.Cell);
  Result := T.Value;
end;

procedure TrackedStrSet(var T: TTrackedStr; const V: string);
begin
  T.Value := V;
  TrackedTouch(T.Cell);
end;

function LatestNew(const InitialVal: string): TLatestStamp;
begin
  Result.Version := 1;
  Result.ValueStr := InitialVal;
end;

procedure LatestPublish(var L: TLatestStamp; const NewVal: string);
begin
  Inc(L.Version);
  L.ValueStr := NewVal;
end;

function LatestPoll(const L: TLatestStamp; var SeenVersion: QWord; out OutVal: string): Boolean;
begin
  if L.Version <> SeenVersion then
  begin
    SeenVersion := L.Version;
    OutVal := L.ValueStr;
    Exit(True);
  end;
  OutVal := L.ValueStr;
  Result := False;
end;

end.
