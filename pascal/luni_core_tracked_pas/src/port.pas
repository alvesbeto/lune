unit port;

{$mode objfpc}{$H+}

{ Port of crates/rune-core/src/tracked.rs — simplified cell versions + region deps. }

interface

uses
  SysUtils;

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

  TTrackedInt = record
    Cell: TTrackedCell;
    Value: Int64;
  end;

function TrackedCellNew: TTrackedCell;
procedure TrackedTouch(var Cell: TTrackedCell);
procedure TrackedReadRecord(const Cell: TTrackedCell);

procedure BeginRegionRecord;
function EndRegionRecord: TRegionDeps;
function RegionDepsUnchanged(const Deps: TRegionDeps): Boolean;

function TrackedIntNew(V: Int64): TTrackedInt;
function TrackedIntGet(var T: TTrackedInt): Int64;
procedure TrackedIntSet(var T: TTrackedInt; V: Int64);
procedure TrackedIntTouch(var T: TTrackedInt);
function TrackedIntVersion(const T: TTrackedInt): QWord;

implementation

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

function TrackedIntNew(V: Int64): TTrackedInt;
begin
  Result.Cell := TrackedCellNew;
  Result.Value := V;
end;

function TrackedIntGet(var T: TTrackedInt): Int64;
begin
  TrackedReadRecord(T.Cell);
  Result := T.Value;
end;

procedure TrackedIntSet(var T: TTrackedInt; V: Int64);
begin
  T.Value := V;
  TrackedTouch(T.Cell);
end;

procedure TrackedIntTouch(var T: TTrackedInt);
begin
  TrackedTouch(T.Cell);
end;

function TrackedIntVersion(const T: TTrackedInt): QWord;
begin
  Result := T.Cell.Version;
end;

end.