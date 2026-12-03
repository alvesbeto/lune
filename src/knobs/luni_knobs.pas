unit luni_knobs;

{$mode objfpc}{$H+}

{ Live parameter registry and preset persistence for Luni
  (ported from crates/rune-knobs architecture). Zero LCL dependencies. }

interface

uses
  SysUtils, Math, fpjson, jsonparser;

type
  TKnobKind = (kkFloat, kkBool);

  TKnobEntry = record
    Name: string;
    Kind: TKnobKind;
    FloatVal: Single;
    MinVal: Single;
    MaxVal: Single;
    BoolVal: Boolean;
  end;

  TKnobRegistry = class
  private
    FEntries: array of TKnobEntry;
    function FindIndex(const Name: string): Integer;
  public
    constructor Create;
    procedure RegisterFloat(const Name: string; Initial, MinV, MaxV: Single);
    procedure RegisterBool(const Name: string; Initial: Boolean);
    function GetFloat(const Name: string; DefaultVal: Single = 0.0): Single;
    procedure SetFloat(const Name: string; Val: Single);
    function GetBool(const Name: string; DefaultVal: Boolean = False): Boolean;
    procedure SetBool(const Name: string; Val: Boolean);
    function ExportJson: string;
    procedure ImportJson(const JsonStr: string);
    function Count: Integer;
    function EntryAt(Idx: Integer): TKnobEntry;
  end;

implementation

constructor TKnobRegistry.Create;
begin
  inherited Create;
  SetLength(FEntries, 0);
end;

function TKnobRegistry.FindIndex(const Name: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FEntries) do
    if FEntries[I].Name = Name then Exit(I);
  Result := -1;
end;

procedure TKnobRegistry.RegisterFloat(const Name: string; Initial, MinV, MaxV: Single);
var
  Idx: Integer;
begin
  Idx := FindIndex(Name);
  if Idx < 0 then
  begin
    Idx := Length(FEntries);
    SetLength(FEntries, Idx + 1);
    FEntries[Idx].Name := Name;
  end;
  FEntries[Idx].Kind := kkFloat;
  FEntries[Idx].MinVal := MinV;
  FEntries[Idx].MaxVal := Max(MinV, MaxV);
  FEntries[Idx].FloatVal := EnsureRange(Initial, FEntries[Idx].MinVal, FEntries[Idx].MaxVal);
end;

procedure TKnobRegistry.RegisterBool(const Name: string; Initial: Boolean);
var
  Idx: Integer;
begin
  Idx := FindIndex(Name);
  if Idx < 0 then
  begin
    Idx := Length(FEntries);
    SetLength(FEntries, Idx + 1);
    FEntries[Idx].Name := Name;
  end;
  FEntries[Idx].Kind := kkBool;
  FEntries[Idx].BoolVal := Initial;
end;

function TKnobRegistry.GetFloat(const Name: string; DefaultVal: Single): Single;
var
  Idx: Integer;
begin
  Idx := FindIndex(Name);
  if (Idx >= 0) and (FEntries[Idx].Kind = kkFloat) then
    Result := FEntries[Idx].FloatVal
  else
    Result := DefaultVal;
end;

procedure TKnobRegistry.SetFloat(const Name: string; Val: Single);
var
  Idx: Integer;
begin
  Idx := FindIndex(Name);
  if Idx < 0 then
    RegisterFloat(Name, Val, Min(0.0, Val), Max(1.0, Val))
  else
    FEntries[Idx].FloatVal := EnsureRange(Val, FEntries[Idx].MinVal, FEntries[Idx].MaxVal);
end;

function TKnobRegistry.GetBool(const Name: string; DefaultVal: Boolean): Boolean;
var
  Idx: Integer;
begin
  Idx := FindIndex(Name);
  if (Idx >= 0) and (FEntries[Idx].Kind = kkBool) then
    Result := FEntries[Idx].BoolVal
  else
    Result := DefaultVal;
end;

procedure TKnobRegistry.SetBool(const Name: string; Val: Boolean);
var
  Idx: Integer;
begin
  Idx := FindIndex(Name);
  if Idx < 0 then
    RegisterBool(Name, Val)
  else
    FEntries[Idx].BoolVal := Val;
end;

function TKnobRegistry.ExportJson: string;
var
  Obj: TJSONObject;
  I: Integer;
begin
  Obj := TJSONObject.Create;
  try
    for I := 0 to High(FEntries) do
      if FEntries[I].Kind = kkFloat then
        Obj.Add(FEntries[I].Name, FEntries[I].FloatVal)
      else
        Obj.Add(FEntries[I].Name, FEntries[I].BoolVal);
    Result := Obj.AsJSON;
  finally
    Obj.Free;
  end;
end;

procedure TKnobRegistry.ImportJson(const JsonStr: string);
var
  Data: TJSONData;
  Obj: TJSONObject;
  I, Idx: Integer;
  K: string;
begin
  Data := GetJSON(JsonStr);
  try
    if not (Data is TJSONObject) then Exit;
    Obj := TJSONObject(Data);
    for I := 0 to Obj.Count - 1 do
    begin
      K := Obj.Names[I];
      Idx := FindIndex(K);
      if Obj.Items[I].JSONType = jtBoolean then
        SetBool(K, Obj.Items[I].AsBoolean)
      else if Obj.Items[I].JSONType = jtNumber then
      begin
        if Idx < 0 then RegisterFloat(K, Obj.Items[I].AsFloat, -1e6, 1e6)
        else SetFloat(K, Obj.Items[I].AsFloat);
      end;
    end;
  finally
    Data.Free;
  end;
end;

function TKnobRegistry.Count: Integer;
begin
  Result := Length(FEntries);
end;

function TKnobRegistry.EntryAt(Idx: Integer): TKnobEntry;
begin
  if (Idx >= 0) and (Idx <= High(FEntries)) then
    Result := FEntries[Idx]
  else
    Result := Default(TKnobEntry);
end;

end.
