unit luni_core_cold;

{$mode objfpc}{$H+}

{ Copy-on-write optional heap fields — parity with crates/rune-core/src/cold.rs. }

interface

uses
  SysUtils;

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
function SharedIntIntoInner(var S: TSharedInt): Integer;
procedure SharedIntDerefMut(var S: TSharedInt; out Value: PInteger);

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

function SharedIntIntoInner(var S: TSharedInt): Integer;
begin
  if S.Rc = nil then
    Result := 0
  else if S.Rc^.Strong = 1 then
  begin
    Result := S.Rc^.Value;
    Dispose(S.Rc);
    S.Rc := nil;
  end
  else
  begin
    Result := S.Rc^.Value;
    SharedRcRelease(S.Rc);
    S.Rc := nil;
  end;
end;

procedure SharedEnsureUnique(var S: TSharedInt);
var
  V: Integer;
  P: PSharedRc;
begin
  if (S.Rc <> nil) and (S.Rc^.Strong = 1) then Exit;
  if S.Rc = nil then
    raise Exception.Create('SharedIntDerefMut: empty');
  V := S.Rc^.Value;
  SharedRcRelease(S.Rc);
  New(P);
  P^.Strong := 1;
  P^.Value := V;
  S.Rc := P;
end;

procedure SharedIntDerefMut(var S: TSharedInt; out Value: PInteger);
begin
  if S.Rc = nil then
    raise Exception.Create('SharedIntDerefMut: empty');
  SharedEnsureUnique(S);
  Value := @S.Rc^.Value;
end;

end.