program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R5(V: Double): Double;
var
  FS: TFormatSettings;
begin
  FS := Default(TFormatSettings);
  FS.DecimalSeparator := '.';
  Result := StrToFloatDef(Format('%.5f', [V], FS), 0.0, FS);
end;

function VecToArr(const V: TPremulRgba): TJSONArray;
var
  I: Integer;
begin
  Result := TJSONArray.Create;
  for I := 0 to 3 do
    Result.Add(R5(V[I]));
end;

function BgraToRgbaArr(const B: TBgraU8): TJSONArray;
begin
  Result := TJSONArray.Create;
  Result.Add(B[2]);
  Result.Add(B[1]);
  Result.Add(B[0]);
  Result.Add(B[3]);
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName, ModeName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  Mode: TBlendMode;
  Src, Dst: TPremulRgba;
  Bgra: TBgraU8;
  V: TPremulRgba;
begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, 'usage: harness <cases.jsonl>');
    Halt(2);
  end;
  SL := TStringList.Create;
  try
    SL.LoadFromFile(ParamStr(1));
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line = '' then Continue;
      Data := GetJSON(Line);
      try
        Obj := TJSONObject(Data);
        FnName := Obj.Strings['fn'];
        Args := Obj.Arrays['args'];
        OutObj := TJSONObject.Create;
        try
          OutObj.Add('fn', FnName);
          if FnName = 'as_u8' then
          begin
            if not BlendModeFromName(Args.Strings[0], Mode) then
              Halt(1);
            OutObj.Add('ok', BlendModeAsU8(Mode));
          end
          else if FnName = 'from_u8' then
          begin
            if BlendModeFromU8(Byte(Trunc(Args.Items[0].AsFloat)), Mode) then
              OutObj.Add('ok', BlendModeName(Mode))
            else
              OutObj.Add('ok', TJSONNull.Create);
          end
          else if FnName = 'name' then
          begin
            Mode := TBlendMode(Trunc(Args.Items[0].AsFloat));
            OutObj.Add('ok', BlendModeName(Mode));
          end
          else if FnName = 'is_normal' then
          begin
            if not BlendModeFromName(Args.Strings[0], Mode) then
              Halt(1);
            OutObj.Add('ok', BlendModeIsNormal(Mode));
          end
          else if FnName = 'preserves_transparent_source' then
          begin
            if not BlendModeFromName(Args.Strings[0], Mode) then
              Halt(1);
            OutObj.Add('ok', BlendModePreservesTransparentSource(Mode));
          end
          else if (FnName = 'blend_premul_f32') or (FnName = 'blend_premul_unorm') then
          begin
            if not BlendModeFromName(Args.Strings[0], Mode) then
              Halt(1);
            Src[0] := Args.Floats[1];
            Src[1] := Args.Floats[2];
            Src[2] := Args.Floats[3];
            Src[3] := Args.Floats[4];
            Dst[0] := Args.Floats[5];
            Dst[1] := Args.Floats[6];
            Dst[2] := Args.Floats[7];
            Dst[3] := Args.Floats[8];
            if FnName = 'blend_premul_f32' then
              V := BlendPremulF32(Mode, Src, Dst)
            else
              V := BlendPremulUnorm(Mode, Src, Dst);
            OutObj.Add('ok', VecToArr(V));
          end
          else if (FnName = 'blend_bgra_u8') or (FnName = 'blend_bgra_u8_nf') then
          begin
            if not BlendModeFromName(Args.Strings[0], Mode) then
              Halt(1);
            Bgra[0] := Trunc(Args.Items[1].AsFloat);
            Bgra[1] := Trunc(Args.Items[2].AsFloat);
            Bgra[2] := Trunc(Args.Items[3].AsFloat);
            Bgra[3] := Trunc(Args.Items[4].AsFloat);
            if FnName = 'blend_bgra_u8_nf' then
              Src := Default(TPremulRgba)
            else
            begin
              Src[0] := Args.Floats[5];
              Src[1] := Args.Floats[6];
              Src[2] := Args.Floats[7];
              Src[3] := Args.Floats[8];
            end;
            BlendBgraU8(Mode, Bgra, Src);
            OutObj.Add('ok', BgraToRgbaArr(Bgra));
          end
          else
            Halt(1);
          WriteLn(OutObj.AsJSON);
        finally
          OutObj.Free;
        end;
      finally
        Data.Free;
      end;
    end;
  finally
    SL.Free;
  end;
end.