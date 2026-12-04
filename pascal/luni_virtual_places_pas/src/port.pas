unit port;

{$mode objfpc}{$H+}

{ From: crates/rune/src/el/virtual_list/places.rs + anchor_delta scroll shift (virtual_list.rs). }

interface

uses
  SysUtils, Classes, Generics.Collections;

type
  TVirtualPlaces = record
    ByHash: specialize TDictionary<QWord, Integer>;
    Collided: specialize TDictionary<string, Integer>;
  end;

  TVirtualRename = record
    Index: Integer;
    OldKey: string;
  end;

procedure VirtualPlacesInit(var P: TVirtualPlaces);
procedure VirtualPlacesDone(var P: TVirtualPlaces);

function VirtualRowKeyHash(const Key: string): QWord;

function VirtualPlacesFromKeysDedupingHash(var Keys: TStringArray;
  HashFn: QWord; ForceHash: Boolean; out Renamed: array of TVirtualRename;
  out RenamedCount: Integer): TVirtualPlaces;

function VirtualPlacesGetHashed(const P: TVirtualPlaces; const Keys: TStringArray;
  const Key: string; Hash: QWord): Integer;

function VirtualPlacesGet(const P: TVirtualPlaces; const Keys: TStringArray;
  const Key: string): Integer;

function VirtualAnchorDelta(KeyFound: Boolean; PadStart, ItemOffset, AnchorOldY: Single): Single;

function VirtualScrollOffsetAfterPrepend(CurrentOffset, PrependHeight, MaxOffset: Single): Single;

implementation

function VirtualRowKeyHash(const Key: string): QWord;
var
  I: Integer;
  H: QWord;
begin
  H := 0;
  for I := 1 to Length(Key) do
    H := (H xor QWord(Ord(Key[I]))) * QWord(1099511628211);
  Result := H;
end;

procedure VirtualPlacesInit(var P: TVirtualPlaces);
begin
  P.ByHash := specialize TDictionary<QWord, Integer>.Create;
  P.Collided := specialize TDictionary<string, Integer>.Create;
end;

procedure VirtualPlacesDone(var P: TVirtualPlaces);
begin
  P.ByHash.Free;
  P.Collided.Free;
end;

function HashOf(const Key: string; HashFn: QWord; ForceHash: Boolean): QWord;
begin
  if ForceHash then
    Result := HashFn
  else
    Result := VirtualRowKeyHash(Key);
end;

function PlacesInsertOrDup(var P: TVirtualPlaces; const Keys: TStringArray;
  const Key: string; Hash: QWord; Index: Integer): Boolean;
var
  Existing: Integer;
begin
  if not P.ByHash.TryGetValue(Hash, Existing) then
  begin
    P.ByHash.Add(Hash, Index);
    Exit(True);
  end;
  if (Keys[Existing] = Key) or P.Collided.ContainsKey(Key) then
    Exit(False);
  P.Collided.Add(Key, Index);
  Result := True;
end;

procedure PlacesInsertHashed(var P: TVirtualPlaces; const Keys: TStringArray;
  const Key: string; Hash: QWord; Index: Integer);
var
  Existing: Integer;
begin
  if not P.ByHash.TryGetValue(Hash, Existing) then
    P.ByHash.Add(Hash, Index)
  else
    P.Collided.Add(Key, Index);
end;

function VirtualPlacesGetHashed(const P: TVirtualPlaces; const Keys: TStringArray;
  const Key: string; Hash: QWord): Integer;
var
  Idx: Integer;
begin
  Result := -1;
  if not P.ByHash.TryGetValue(Hash, Idx) then
    Exit;
  if (Idx >= 0) and (Idx <= High(Keys)) and (Keys[Idx] = Key) then
    Exit(Idx);
  if P.Collided.Count = 0 then
    Exit;
  if P.Collided.TryGetValue(Key, Idx) then
    Result := Idx;
end;

function FinishDeduping(var P: TVirtualPlaces; var Keys: TStringArray;
  const DupIndices: array of Integer; HashFn: QWord; ForceHash: Boolean;
  out Renamed: array of TVirtualRename; out RenamedCount: Integer): Integer;
var
  I, N, CandidateN: Integer;
  OldKey, Candidate: string;
  NextDup: specialize TDictionary<string, Integer>;
begin
  RenamedCount := 0;
  NextDup := specialize TDictionary<string, Integer>.Create;
  try
    for I := 0 to High(DupIndices) do
    begin
      N := DupIndices[I];
      OldKey := Keys[N];
      if not NextDup.TryGetValue(OldKey, CandidateN) then
        CandidateN := 1;
      repeat
        Candidate := OldKey + '#dup' + IntToStr(CandidateN);
        if VirtualPlacesGetHashed(P, Keys, Candidate, HashOf(Candidate, HashFn, ForceHash)) < 0 then
          Break;
        Inc(CandidateN);
      until False;
      Keys[N] := Candidate;
      PlacesInsertHashed(P, Keys, Candidate, HashOf(Candidate, HashFn, ForceHash), N);
      NextDup.AddOrSetValue(OldKey, CandidateN + 1);
      if RenamedCount <= High(Renamed) then
      begin
        Renamed[RenamedCount].Index := N;
        Renamed[RenamedCount].OldKey := OldKey;
        Inc(RenamedCount);
      end;
    end;
  finally
    NextDup.Free;
  end;
  Result := RenamedCount;
end;

function VirtualPlacesFromKeysDedupingHash(var Keys: TStringArray;
  HashFn: QWord; ForceHash: Boolean; out Renamed: array of TVirtualRename;
  out RenamedCount: Integer): TVirtualPlaces;
var
  I: Integer;
  Dups: array of Integer;
  DupCount: Integer;
  H: QWord;
begin
  VirtualPlacesInit(Result);
  RenamedCount := 0;
  DupCount := 0;
  SetLength(Dups, Length(Keys));
  for I := 0 to High(Keys) do
  begin
    H := HashOf(Keys[I], HashFn, ForceHash);
    if not PlacesInsertOrDup(Result, Keys, Keys[I], H, I) then
    begin
      Dups[DupCount] := I;
      Inc(DupCount);
    end;
  end;
  if DupCount > 0 then
  begin
    SetLength(Dups, DupCount);
    FinishDeduping(Result, Keys, Dups, HashFn, ForceHash, Renamed, RenamedCount);
  end;
end;

function VirtualPlacesGet(const P: TVirtualPlaces; const Keys: TStringArray;
  const Key: string): Integer;
begin
  Result := VirtualPlacesGetHashed(P, Keys, Key, VirtualRowKeyHash(Key));
end;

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