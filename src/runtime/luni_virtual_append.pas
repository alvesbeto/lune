unit luni_virtual_append;

{$mode objfpc}{$H+}

{ Append-only fast path for virtual_rows keys (Rune `el/virtual_list/append.rs`). }

interface

uses
  SysUtils;

type
  TVirtualKeyAtProc = function(State: Pointer; Index: Integer): string;

function VirtualAppendProbeIndices(KeyLen: Integer; out I0, I1, I2: Integer): Integer;

function VirtualAppendMismatchIndex(const CachedKeys: TStringArray; State: Pointer;
  KeyAt: TVirtualKeyAtProc): Integer;

function VirtualAppendNewKeysValid(const CachedKeys: TStringArray; NewCount: Integer;
  State: Pointer; KeyAt: TVirtualKeyAtProc): Boolean;

function VirtualTryAppendKeys(var CachedKeys: TStringArray; NewCount: Integer; State: Pointer;
  KeyAt: TVirtualKeyAtProc): Boolean;

procedure VirtualRebuildAllKeys(var CachedKeys: TStringArray; Count: Integer; State: Pointer;
  KeyAt: TVirtualKeyAtProc);

implementation

function KeyIndexOf(const Keys: TStringArray; const Key: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(Keys) do
    if Keys[I] = Key then
      Exit(I);
end;

function VirtualAppendProbeIndices(KeyLen: Integer; out I0, I1, I2: Integer): Integer;
begin
  Result := 0;
  if KeyLen <= 0 then
    Exit;
  I0 := 0;
  I1 := KeyLen div 2;
  I2 := KeyLen - 1;
  if KeyLen = 1 then
  begin
    I1 := 0;
    I2 := 0;
    Result := 1;
    Exit;
  end;
  if I1 = I0 then
    Result := 2
  else if I2 = I1 then
    Result := 2
  else if I2 = I0 then
    Result := 2
  else
    Result := 3;
end;

function VirtualAppendMismatchIndex(const CachedKeys: TStringArray; State: Pointer;
  KeyAt: TVirtualKeyAtProc): Integer;
var
  Len, I0, I1, I2, NProbes, I: Integer;
  Got: string;
  Seen: array[0..2] of Integer;
  J, K: Integer;
  Dup: Boolean;
begin
  Result := -1;
  Len := Length(CachedKeys);
  if Len = 0 then
    Exit;
  NProbes := VirtualAppendProbeIndices(Len, I0, I1, I2);
  Seen[0] := I0;
  Seen[1] := I1;
  Seen[2] := I2;
  for J := 0 to NProbes - 1 do
  begin
    I := Seen[J];
    Dup := False;
    for K := 0 to J - 1 do
      if Seen[K] = I then
        Dup := True;
    if Dup then
      Continue;
    Got := KeyAt(State, I);
    if Got <> CachedKeys[I] then
      Exit(I);
  end;
end;

function VirtualAppendNewKeysValid(const CachedKeys: TStringArray; NewCount: Integer;
  State: Pointer; KeyAt: TVirtualKeyAtProc): Boolean;
var
  I, J, Base, Slot: Integer;
  K: string;
  NewPart: TStringArray;
begin
  Result := False;
  if NewCount <= Length(CachedKeys) then
    Exit;
  Base := Length(CachedKeys);
  SetLength(NewPart, NewCount - Base);
  for I := Base to NewCount - 1 do
  begin
    K := KeyAt(State, I);
    if KeyIndexOf(CachedKeys, K) >= 0 then
      Exit;
    Slot := I - Base;
    for J := 0 to Slot - 1 do
      if NewPart[J] = K then
        Exit;
    NewPart[Slot] := K;
  end;
  Result := True;
end;

function VirtualTryAppendKeys(var CachedKeys: TStringArray; NewCount: Integer; State: Pointer;
  KeyAt: TVirtualKeyAtProc): Boolean;
var
  I: Integer;
  Base: Integer;
begin
  Result := False;
  if (Length(CachedKeys) = 0) or (NewCount <= Length(CachedKeys)) then
    Exit;
  if VirtualAppendMismatchIndex(CachedKeys, State, KeyAt) >= 0 then
    Exit;
  if not VirtualAppendNewKeysValid(CachedKeys, NewCount, State, KeyAt) then
    Exit;
  Base := Length(CachedKeys);
  SetLength(CachedKeys, NewCount);
  for I := Base to NewCount - 1 do
    CachedKeys[I] := KeyAt(State, I);
  Result := True;
end;

procedure VirtualRebuildAllKeys(var CachedKeys: TStringArray; Count: Integer; State: Pointer;
  KeyAt: TVirtualKeyAtProc);
var
  I: Integer;
begin
  SetLength(CachedKeys, Count);
  for I := 0 to Count - 1 do
    CachedKeys[I] := KeyAt(State, I);
end;

end.