unit port;

{ From: crates/rune-core/src/cold.rs (rust) }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, fpjson;

const
  COLD_INT_EMPTY = 0;

type
  PColdRc = ^TColdRc;
  TColdRc = record
    Strong: Integer;
    Value: Integer;
  end;

  TColdInt = record
    Rc: PColdRc;
  end;

  PSharedRc = ^TSharedRc;
  TSharedRc = record
    Strong: Integer;
    Value: Integer;
  end;

  TSharedInt = record
    Rc: PSharedRc;
  end;

function ColdIntDefault: TColdInt;
function ColdIntIsEmpty(const C: TColdInt): Boolean;
function ColdIntPeek(const C: TColdInt): Integer;
function ColdIntStrongCount(const C: TColdInt): Integer;
function ColdIntPtrEq(const A, B: TColdInt): Boolean;
function ColdIntFromOwned(Value: Integer): TColdInt;
procedure ColdIntAssign(var Dst: TColdInt; const Src: TColdInt);
procedure ColdIntRelease(var C: TColdInt);
function ColdIntIntoOwned(var C: TColdInt): Integer;
function ColdIntGetMutIfSome(var C: TColdInt; out Value: PInteger): Boolean;
procedure ColdIntDerefMut(var C: TColdInt; out Value: PInteger);

function SharedIntNew(Value: Integer): TSharedInt;
procedure SharedIntAssign(var Dst: TSharedInt; const Src: TSharedInt);
procedure SharedIntRelease(var S: TSharedInt);
function SharedIntStrongCount(const S: TSharedInt): Integer;
function SharedIntPtrEq(const A, B: TSharedInt): Boolean;
procedure SharedIntDerefMut(var S: TSharedInt; out Value: PInteger);

function ColdProbeDefaultEmpty: TJSONObject;
function ColdProbeFromOwned: TJSONObject;
function ColdProbeCloneShare: TJSONObject;
function ColdProbeMutCow: TJSONObject;
function ColdProbeIntoOwnedUnique: TJSONObject;
function ColdProbeGetMutIfEmpty: TJSONObject;
function ColdProbeDerefMutInserts: TJSONObject;
function ColdProbeSharedCloneShare: TJSONObject;
function ColdProbeSharedMutCow: TJSONObject;

implementation

procedure ColdRcRelease(var P: PColdRc);
begin
  if P = nil then Exit;
  Dec(P^.Strong);
  if P^.Strong <= 0 then
  begin
    Dispose(P);
    P := nil;
  end;
end;

function ColdIntDefault: TColdInt;
begin
  Result.Rc := nil;
end;

function ColdIntIsEmpty(const C: TColdInt): Boolean;
begin
  Result := C.Rc = nil;
end;

function ColdIntPeek(const C: TColdInt): Integer;
begin
  if C.Rc = nil then Result := COLD_INT_EMPTY
  else Result := C.Rc^.Value;
end;

function ColdIntStrongCount(const C: TColdInt): Integer;
begin
  if C.Rc = nil then Result := 0
  else Result := C.Rc^.Strong;
end;

function ColdIntPtrEq(const A, B: TColdInt): Boolean;
begin
  Result := A.Rc = B.Rc;
end;

function ColdIntFromOwned(Value: Integer): TColdInt;
begin
  New(Result.Rc);
  Result.Rc^.Strong := 1;
  Result.Rc^.Value := Value;
end;

procedure ColdIntAssign(var Dst: TColdInt; const Src: TColdInt);
begin
  if Dst.Rc = Src.Rc then Exit;
  ColdRcRelease(Dst.Rc);
  Dst.Rc := Src.Rc;
  if Dst.Rc <> nil then Inc(Dst.Rc^.Strong);
end;

procedure ColdIntRelease(var C: TColdInt);
begin
  ColdRcRelease(C.Rc);
  C.Rc := nil;
end;

procedure ColdEnsureUnique(var C: TColdInt);
var
  V: Integer;
  P: PColdRc;
begin
  if (C.Rc <> nil) and (C.Rc^.Strong = 1) then Exit;
  if C.Rc = nil then V := COLD_INT_EMPTY
  else V := C.Rc^.Value;
  ColdRcRelease(C.Rc);
  New(P);
  P^.Strong := 1;
  P^.Value := V;
  C.Rc := P;
end;

function ColdIntIntoOwned(var C: TColdInt): Integer;
begin
  if C.Rc = nil then
    Result := COLD_INT_EMPTY
  else if C.Rc^.Strong = 1 then
  begin
    Result := C.Rc^.Value;
    Dispose(C.Rc);
    C.Rc := nil;
  end
  else
  begin
    Result := C.Rc^.Value;
    ColdRcRelease(C.Rc);
    C.Rc := nil;
  end;
end;

function ColdIntGetMutIfSome(var C: TColdInt; out Value: PInteger): Boolean;
begin
  if C.Rc = nil then
  begin
    Value := nil;
    Exit(False);
  end;
  ColdEnsureUnique(C);
  Value := @C.Rc^.Value;
  Result := True;
end;

procedure ColdIntDerefMut(var C: TColdInt; out Value: PInteger);
begin
  ColdEnsureUnique(C);
  if C.Rc = nil then
  begin
    New(C.Rc);
    C.Rc^.Strong := 1;
    C.Rc^.Value := COLD_INT_EMPTY;
  end;
  Value := @C.Rc^.Value;
end;

procedure SharedRcRelease(var P: PSharedRc);
begin
  if P = nil then Exit;
  Dec(P^.Strong);
  if P^.Strong <= 0 then
  begin
    Dispose(P);
    P := nil;
  end;
end;

function SharedIntNew(Value: Integer): TSharedInt;
begin
  New(Result.Rc);
  Result.Rc^.Strong := 1;
  Result.Rc^.Value := Value;
end;

procedure SharedIntAssign(var Dst: TSharedInt; const Src: TSharedInt);
begin
  if Dst.Rc = Src.Rc then Exit;
  SharedRcRelease(Dst.Rc);
  Dst.Rc := Src.Rc;
  if Dst.Rc <> nil then Inc(Dst.Rc^.Strong);
end;

procedure SharedIntRelease(var S: TSharedInt);
begin
  SharedRcRelease(S.Rc);
  S.Rc := nil;
end;

function SharedIntStrongCount(const S: TSharedInt): Integer;
begin
  if S.Rc = nil then Result := 0
  else Result := S.Rc^.Strong;
end;

function SharedIntPtrEq(const A, B: TSharedInt): Boolean;
begin
  Result := A.Rc = B.Rc;
end;

procedure SharedEnsureUnique(var S: TSharedInt);
var
  V: Integer;
  P: PSharedRc;
begin
  if (S.Rc <> nil) and (S.Rc^.Strong = 1) then Exit;
  V := S.Rc^.Value;
  SharedRcRelease(S.Rc);
  New(P);
  P^.Strong := 1;
  P^.Value := V;
  S.Rc := P;
end;

procedure SharedIntDerefMut(var S: TSharedInt; out Value: PInteger);
begin
  SharedEnsureUnique(S);
  Value := @S.Rc^.Value;
end;

function ColdProbeDefaultEmpty: TJSONObject;
var
  C: TColdInt;
begin
  C := ColdIntDefault;
  Result := TJSONObject.Create;
  Result.Add('empty', ColdIntIsEmpty(C));
  Result.Add('peek', ColdIntPeek(C));
  Result.Add('strong', ColdIntStrongCount(C));
end;

function ColdProbeFromOwned: TJSONObject;
var
  C: TColdInt;
begin
  C := ColdIntFromOwned(42);
  try
    Result := TJSONObject.Create;
    Result.Add('empty', ColdIntIsEmpty(C));
    Result.Add('peek', ColdIntPeek(C));
    Result.Add('strong', ColdIntStrongCount(C));
  finally
    ColdIntRelease(C);
  end;
end;

function ColdProbeCloneShare: TJSONObject;
var
  A, B: TColdInt;
begin
  A := ColdIntFromOwned(1);
  ColdIntAssign(B, A);
  try
    Result := TJSONObject.Create;
    Result.Add('ptr_eq', ColdIntPtrEq(A, B));
    Result.Add('strong', ColdIntStrongCount(A));
  finally
    ColdIntRelease(B);
    ColdIntRelease(A);
  end;
end;

function ColdProbeMutCow: TJSONObject;
var
  Orig, Fork: TColdInt;
  P: PInteger;
begin
  Orig := ColdIntFromOwned(1);
  ColdIntAssign(Fork, Orig);
  try
    ColdIntDerefMut(Fork, P);
    P^ := 2;
    Result := TJSONObject.Create;
    Result.Add('ptr_eq', ColdIntPtrEq(Orig, Fork));
    Result.Add('orig', ColdIntPeek(Orig));
    Result.Add('fork', ColdIntPeek(Fork));
  finally
    ColdIntRelease(Fork);
    ColdIntRelease(Orig);
  end;
end;

function ColdProbeIntoOwnedUnique: TJSONObject;
var
  C: TColdInt;
  Owned: Integer;
begin
  C := ColdIntFromOwned(77);
  Owned := ColdIntIntoOwned(C);
  try
    Result := TJSONObject.Create;
    Result.Add('owned', Owned);
    Result.Add('empty_after', ColdIntIsEmpty(C));
  finally
    ColdIntRelease(C);
  end;
end;

function ColdProbeGetMutIfEmpty: TJSONObject;
var
  C: TColdInt;
  P: PInteger;
  Had: Boolean;
begin
  C := ColdIntDefault;
  Had := ColdIntGetMutIfSome(C, P);
  try
    Result := TJSONObject.Create;
    Result.Add('mut', Had);
  finally
    ColdIntRelease(C);
  end;
end;

function ColdProbeDerefMutInserts: TJSONObject;
var
  C: TColdInt;
  P: PInteger;
begin
  C := ColdIntDefault;
  try
    ColdIntDerefMut(C, P);
    P^ := 5;
    Result := TJSONObject.Create;
    Result.Add('peek', ColdIntPeek(C));
    Result.Add('strong', ColdIntStrongCount(C));
  finally
    ColdIntRelease(C);
  end;
end;

function ColdProbeSharedCloneShare: TJSONObject;
var
  A, B: TSharedInt;
begin
  A := SharedIntNew(9);
  SharedIntAssign(B, A);
  try
    Result := TJSONObject.Create;
    Result.Add('ptr_eq', SharedIntPtrEq(A, B));
    Result.Add('strong', SharedIntStrongCount(A));
  finally
    SharedIntRelease(B);
    SharedIntRelease(A);
  end;
end;

function ColdProbeSharedMutCow: TJSONObject;
var
  Orig, Fork: TSharedInt;
  P: PInteger;
begin
  Orig := SharedIntNew(3);
  SharedIntAssign(Fork, Orig);
  try
    SharedIntDerefMut(Fork, P);
    P^ := 4;
    Result := TJSONObject.Create;
    Result.Add('ptr_eq', SharedIntPtrEq(Orig, Fork));
    Result.Add('orig', Orig.Rc^.Value);
    Result.Add('fork', Fork.Rc^.Value);
  finally
    SharedIntRelease(Fork);
    SharedIntRelease(Orig);
  end;
end;

end.