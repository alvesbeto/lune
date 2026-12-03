unit luni_perf;

{$mode objfpc}{$H+}

{ Process telemetry, frame-time percentile statistics, and stall incident detection
  for Luni (ported from crates/rune-perf and procwatch architecture).
  Reads Linux /proc/self/statm & /proc/self/fd when available. Zero LCL dependencies. }

interface

uses
  SysUtils, Classes, Math, fpjson;

const
  PERF_RING_CAPACITY = 240;

type
  TPerfSnapshot = record
    SampleCount: Integer;
    AvgFrameMs: Single;
    P95FrameMs: Single;
    MaxFrameMs: Single;
    FpsEstimate: Single;
    StallCount: Integer;
    RssBytes: QWord;
    OpenFds: Integer;
  end;

  TPerfMonitor = class
  private
    FFramesMs: array[0..PERF_RING_CAPACITY - 1] of Single;
    FWriteIdx: Integer;
    FCount: Integer;
    FStallThresholdMs: Single;
    FStallCount: Integer;
  public
    constructor Create(StallThresholdMs: Single = 33.3);
    procedure RecordFrameMs(Ms: Single);
    procedure RecordFrameDt(DtSec: Double);
    function Snapshot: TPerfSnapshot;
    function SnapshotJson: string;
    property StallThresholdMs: Single read FStallThresholdMs write FStallThresholdMs;
  end;

function ReadProcessRssBytes: QWord;
function ReadProcessOpenFds: Integer;

implementation

function ReadProcessRssBytes: QWord;
var
  F: TextFile;
  Line, Tok: string;
  P: Integer;
  RssPages: QWord;
begin
  Result := 0;
  if not FileExists('/proc/self/statm') then Exit;
  AssignFile(F, '/proc/self/statm');
  try
    Reset(F);
    ReadLn(F, Line);
    CloseFile(F);
    Line := Trim(Line);
    P := Pos(' ', Line);
    if P > 0 then
    begin
      Tok := Trim(Copy(Line, P + 1, Length(Line)));
      P := Pos(' ', Tok);
      if P > 0 then Tok := Copy(Tok, 1, P - 1);
      RssPages := StrToQWordDef(Tok, 0);
      Result := RssPages * 4096;
    end;
  except
    Result := 0;
  end;
end;

function ReadProcessOpenFds: Integer;
var
  SR: TSearchRec;
begin
  Result := 0;
  if not DirectoryExists('/proc/self/fd') then Exit(-1);
  if FindFirst('/proc/self/fd/*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
        Inc(Result);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

constructor TPerfMonitor.Create(StallThresholdMs: Single);
var
  I: Integer;
begin
  inherited Create;
  for I := 0 to PERF_RING_CAPACITY - 1 do FFramesMs[I] := 0.0;
  FWriteIdx := 0;
  FCount := 0;
  FStallThresholdMs := StallThresholdMs;
  FStallCount := 0;
end;

procedure TPerfMonitor.RecordFrameMs(Ms: Single);
begin
  if Ms < 0.0 then Ms := 0.0;
  FFramesMs[FWriteIdx] := Ms;
  FWriteIdx := (FWriteIdx + 1) mod PERF_RING_CAPACITY;
  if FCount < PERF_RING_CAPACITY then Inc(FCount);
  if Ms > FStallThresholdMs then Inc(FStallCount);
end;

procedure TPerfMonitor.RecordFrameDt(DtSec: Double);
begin
  RecordFrameMs(Single(DtSec * 1000.0));
end;

function TPerfMonitor.Snapshot: TPerfSnapshot;
var
  Sorted: array of Single;
  I, J, P95Idx: Integer;
  SumMs, Tmp: Single;
begin
  Result := Default(TPerfSnapshot);
  Result.SampleCount := FCount;
  Result.StallCount := FStallCount;
  Result.RssBytes := ReadProcessRssBytes;
  Result.OpenFds := ReadProcessOpenFds;
  if FCount = 0 then Exit;

  SetLength(Sorted, FCount);
  SumMs := 0.0;
  for I := 0 to FCount - 1 do
  begin
    Sorted[I] := FFramesMs[I];
    SumMs := SumMs + Sorted[I];
    if Sorted[I] > Result.MaxFrameMs then
      Result.MaxFrameMs := Sorted[I];
  end;

  for I := 1 to FCount - 1 do
  begin
    Tmp := Sorted[I];
    J := I - 1;
    while (J >= 0) and (Sorted[J] > Tmp) do
    begin
      Sorted[J + 1] := Sorted[J];
      Dec(J);
    end;
    Sorted[J + 1] := Tmp;
  end;

  Result.AvgFrameMs := SumMs / FCount;
  P95Idx := Round(0.95 * (FCount - 1));
  Result.P95FrameMs := Sorted[P95Idx];
  if Result.AvgFrameMs > 1e-4 then
    Result.FpsEstimate := 1000.0 / Result.AvgFrameMs
  else
    Result.FpsEstimate := 0.0;
end;

function TPerfMonitor.SnapshotJson: string;
var
  S: TPerfSnapshot;
  Obj: TJSONObject;
begin
  S := Snapshot;
  Obj := TJSONObject.Create;
  try
    Obj.Add('samples', S.SampleCount);
    Obj.Add('avg_ms', S.AvgFrameMs);
    Obj.Add('p95_ms', S.P95FrameMs);
    Obj.Add('max_ms', S.MaxFrameMs);
    Obj.Add('fps', S.FpsEstimate);
    Obj.Add('stalls', S.StallCount);
    Obj.Add('rss_bytes', Int64(S.RssBytes));
    Obj.Add('open_fds', S.OpenFds);
    Result := Obj.AsJSON;
  finally
    Obj.Free;
  end;
end;

end.
