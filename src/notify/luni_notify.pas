unit luni_notify;

{$mode objfpc}{$H+}

{ Desktop notification dispatcher and in-app toast queue for Luni
  (ported from crates/rune-notify architecture).
  Uses Linux notify-send when available and maintains an in-app expiring queue
  with TLiveFloat opacity handles for overlay rendering. Zero LCL dependencies. }

interface

uses
  SysUtils, Process, luni_core_live;

type
  TNotifyUrgency = (nuLow, nuNormal, nuCritical);

  TNotifyItem = record
    Id: Integer;
    Title: string;
    Body: string;
    AccentIdx: Integer;
    Urgency: TNotifyUrgency;
    RemainingSec: Double;
    Opacity: TLiveFloat;
  end;

  TNotifyItemArray = array of TNotifyItem;

  TLuniNotifyQueue = class
  private
    FItems: TNotifyItemArray;
    FNextId: Integer;
  public
    constructor Create;
    function Push(const Title, Body: string; DurationSec: Double = 3.5;
      AccentIdx: Integer = 0; Urgency: TNotifyUrgency = nuNormal): Integer;
    procedure Dismiss(Id: Integer);
    procedure Step(Dt: Double);
    function ActiveCount: Integer;
    function Items: TNotifyItemArray;
  end;

function SendDesktopNotification(const Summary, Body: string;
  Urgency: TNotifyUrgency = nuNormal; TimeoutMs: Integer = 4000): Boolean;

implementation

function SendDesktopNotification(const Summary, Body: string;
  Urgency: TNotifyUrgency; TimeoutMs: Integer): Boolean;
var
  P: TProcess;
  UrgStr: string;
begin
  Result := False;
  if not FileExists('/usr/bin/notify-send') then Exit(False);
  case Urgency of
    nuLow:      UrgStr := 'low';
    nuNormal:   UrgStr := 'normal';
    nuCritical: UrgStr := 'critical';
  end;
  P := TProcess.Create(nil);
  try
    P.Executable := '/usr/bin/notify-send';
    P.Parameters.Add('-u');
    P.Parameters.Add(UrgStr);
    P.Parameters.Add('-t');
    P.Parameters.Add(IntToStr(TimeoutMs));
    P.Parameters.Add(Summary);
    if Body <> '' then P.Parameters.Add(Body);
    P.Options := [poNoConsole];
    try
      P.Execute;
      Result := True;
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

constructor TLuniNotifyQueue.Create;
begin
  inherited Create;
  SetLength(FItems, 0);
  FNextId := 1;
end;

function TLuniNotifyQueue.Push(const Title, Body: string; DurationSec: Double;
  AccentIdx: Integer; Urgency: TNotifyUrgency): Integer;
var
  N: Integer;
begin
  N := Length(FItems);
  SetLength(FItems, N + 1);
  Result := FNextId;
  Inc(FNextId);
  FItems[N].Id := Result;
  FItems[N].Title := Title;
  FItems[N].Body := Body;
  FItems[N].AccentIdx := AccentIdx;
  FItems[N].Urgency := Urgency;
  FItems[N].RemainingSec := DurationSec;
  FItems[N].Opacity := LiveFloatNew(0.0, 0.18);
  LiveFloatSet(FItems[N].Opacity, 1.0);
end;

procedure TLuniNotifyQueue.Dismiss(Id: Integer);
var
  I, J: Integer;
begin
  for I := 0 to High(FItems) do
    if FItems[I].Id = Id then
    begin
      for J := I to High(FItems) - 1 do
        FItems[J] := FItems[J + 1];
      SetLength(FItems, Length(FItems) - 1);
      Exit;
    end;
end;

procedure TLuniNotifyQueue.Step(Dt: Double);
var
  I, WriteIdx: Integer;
begin
  WriteIdx := 0;
  for I := 0 to High(FItems) do
  begin
    FItems[I].RemainingSec := FItems[I].RemainingSec - Dt;
    if FItems[I].RemainingSec <= 0.25 then
      LiveFloatSet(FItems[I].Opacity, 0.0);
    LiveFloatStep(FItems[I].Opacity, Dt);
    if FItems[I].RemainingSec > 0.0 then
    begin
      if WriteIdx <> I then
        FItems[WriteIdx] := FItems[I];
      Inc(WriteIdx);
    end;
  end;
  SetLength(FItems, WriteIdx);
end;

function TLuniNotifyQueue.ActiveCount: Integer;
begin
  Result := Length(FItems);
end;

function TLuniNotifyQueue.Items: TNotifyItemArray;
begin
  Result := FItems;
end;

end.
