unit luni_platform_dialogs;

{$mode objfpc}{$H+}

{ Desktop file picker and XDND URI-list payload utilities for Luni
  (ported from crates/rune/src/platform/dialogs & xdnd). Zero LCL dependencies. }

interface

uses
  SysUtils, Classes, Process;

function DecodeFileUri(const RawUri: string): string;
function ParseUriListPayload(const Payload: string): TStringArray;
function PickOpenFile(const Title: string = 'Open File'): string;
function PickSaveFile(const Title: string = 'Save File'; const DefaultName: string = ''): string;

implementation

function HexVal(Ch: Char): Integer; inline;
begin
  if (Ch >= '0') and (Ch <= '9') then Result := Ord(Ch) - Ord('0')
  else if (Ch >= 'a') and (Ch <= 'f') then Result := 10 + Ord(Ch) - Ord('a')
  else if (Ch >= 'A') and (Ch <= 'F') then Result := 10 + Ord(Ch) - Ord('A')
  else Result := -1;
end;

function DecodeFileUri(const RawUri: string): string;
var
  S, OutStr: string;
  I, N, H1, H2: Integer;
begin
  S := Trim(RawUri);
  if Pos('file://localhost', S) = 1 then
    Delete(S, 1, Length('file://localhost'))
  else if Pos('file://', S) = 1 then
    Delete(S, 1, Length('file://'));

  OutStr := '';
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    if (S[I] = '%') and (I + 2 <= N) then
    begin
      H1 := HexVal(S[I + 1]);
      H2 := HexVal(S[I + 2]);
      if (H1 >= 0) and (H2 >= 0) then
      begin
        OutStr := OutStr + Chr((H1 shl 4) or H2);
        Inc(I, 3);
        Continue;
      end;
    end;
    OutStr := OutStr + S[I];
    Inc(I);
  end;
  Result := OutStr;
end;

function ParseUriListPayload(const Payload: string): TStringArray;
var
  SL: TStringList;
  I, OutN: Integer;
  Line, Decoded: string;
begin
  SetLength(Result, 0);
  SL := TStringList.Create;
  try
    SL.Text := Payload;
    OutN := 0;
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if (Line = '') or (Line[1] = '#') then Continue;
      Decoded := DecodeFileUri(Line);
      if Decoded <> '' then
      begin
        SetLength(Result, OutN + 1);
        Result[OutN] := Decoded;
        Inc(OutN);
      end;
    end;
  finally
    SL.Free;
  end;
end;

function RunPickerCmd(const Exe: string; const Params: array of string): string;
var
  P: TProcess;
  SL: TStringList;
  I: Integer;
begin
  Result := '';
  if not FileExists(Exe) then Exit;
  P := TProcess.Create(nil);
  SL := TStringList.Create;
  try
    P.Executable := Exe;
    for I := 0 to High(Params) do P.Parameters.Add(Params[I]);
    P.Options := [poUsePipes, poWaitOnExit];
    try
      P.Execute;
      if P.ExitStatus = 0 then
      begin
        SL.LoadFromStream(P.Output);
        if SL.Count > 0 then Result := Trim(SL[0]);
      end;
    except
      Result := '';
    end;
  finally
    SL.Free;
    P.Free;
  end;
end;

function PickOpenFile(const Title: string): string;
begin
  Result := RunPickerCmd('/usr/bin/zenity', ['--file-selection', '--title=' + Title]);
  if Result = '' then
    Result := RunPickerCmd('/usr/bin/kdialog', ['--getopenfilename', '.', '--title', Title]);
end;

function PickSaveFile(const Title: string; const DefaultName: string): string;
begin
  if DefaultName <> '' then
    Result := RunPickerCmd('/usr/bin/zenity',
      ['--file-selection', '--save', '--confirm-overwrite', '--filename=' + DefaultName, '--title=' + Title])
  else
    Result := RunPickerCmd('/usr/bin/zenity',
      ['--file-selection', '--save', '--confirm-overwrite', '--title=' + Title]);
  if Result = '' then
    Result := RunPickerCmd('/usr/bin/kdialog', ['--getsavefilename', DefaultName, '--title', Title]);
end;

end.
