program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Math, fpjson, jsonparser, port;

function R5(V: Double): Double;
var
  FS: TFormatSettings;
begin
  FS := Default(TFormatSettings);
  FS.DecimalSeparator := '.';
  Result := StrToFloatDef(Format('%.5f', [V], FS), 0.0, FS);
end;

function R5Arr(const V: TRgba4): TJSONArray;
var
  I: Integer;
begin
  Result := TJSONArray.Create;
  for I := 0 to 3 do
    Result.Add(R5(V[I]));
end;

function MatFromSpec(const Spec: string; Arg: Single): TColorMatrix;
begin
  case LowerCase(Spec) of
    'identity': Result := ColorMatrixIdentity;
    'brightness': Result := ColorMatrixBrightness(Arg);
    'contrast': Result := ColorMatrixContrast(Arg);
    'saturate': Result := ColorMatrixSaturate(Arg);
    'grayscale': Result := ColorMatrixGrayscale(Arg);
    'sepia': Result := ColorMatrixSepia(Arg);
    'invert': Result := ColorMatrixInvert(Arg);
    'hue_rotate': Result := ColorMatrixHueRotate(Arg);
    'hue_rotate_deg': Result := ColorMatrixHueRotateDeg(Arg);
    'opacity': Result := ColorMatrixOpacity(Arg);
    'luminance_to_alpha': Result := ColorMatrixLuminanceToAlpha;
  else
    Halt(1);
  end;
end;

function ArgsToRgba(Args: TJSONArray; Start: Integer): TRgba4;
begin
  Result[0] := Args.Floats[Start];
  Result[1] := Args.Floats[Start + 1];
  Result[2] := Args.Floats[Start + 2];
  Result[3] := Args.Floats[Start + 3];
end;

var
  SL: TStringList;
  I, J: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj: TJSONObject;
  Args: TJSONArray;
  M, M2, Chain: TColorMatrix;
  Rgba, Out: TRgba4;
  CP: TColorPort;
  Coefs: array[0..19] of Single;
  Pixels: array of Byte;
  Arr: TJSONArray;
begin
  if ParamCount < 1 then Halt(2);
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
          if FnName = 'is_identity' then
          begin
            M := MatFromSpec(Args.Strings[0], Args.Floats[1]);
            OutObj.Add('ok', ColorMatrixIsIdentity(M));
          end
          else if FnName = 'is_finite_nan' then
          begin
            for J := 0 to 19 do Coefs[J] := NaN;
            M := ColorMatrixFromArray(Coefs);
            OutObj.Add('ok', ColorMatrixIsFinite(M));
          end
          else if FnName = 'is_finite' then
          begin
            for J := 0 to 19 do
            begin
              if J < Args.Count then Coefs[J] := Args.Items[J].AsFloat
              else Coefs[J] := 0.0;
            end;
            M := ColorMatrixFromArray(Coefs);
            OutObj.Add('ok', ColorMatrixIsFinite(M));
          end
          else if FnName = 'apply_srgb' then
          begin
            M := MatFromSpec(Args.Strings[0], Args.Floats[1]);
            Rgba := ArgsToRgba(Args, 2);
            Out := ColorMatrixApplySrgb(M, Rgba);
            OutObj.Add('ok', R5Arr(Out));
          end
          else if FnName = 'apply_srgb_unclamped' then
          begin
            M := MatFromSpec(Args.Strings[0], Args.Floats[1]);
            Rgba := ArgsToRgba(Args, 2);
            Out := ColorMatrixApplySrgbUnclamped(M, Rgba);
            OutObj.Add('ok', R5Arr(Out));
          end
          else if FnName = 'then_apply_srgb' then
          begin
            M := MatFromSpec(Args.Strings[0], Args.Floats[1]);
            M2 := MatFromSpec(Args.Strings[2], Args.Floats[3]);
            Chain := ColorMatrixThen(M, M2);
            Rgba := ArgsToRgba(Args, 4);
            Out := ColorMatrixApplySrgbUnclamped(Chain, Rgba);
            OutObj.Add('ok', R5Arr(Out));
          end
          else if FnName = 'mix_coeff0' then
          begin
            M := ColorMatrixMix(ColorMatrixIdentity, ColorMatrixSepia(1.0), Args.Floats[0]);
            OutObj.Add('ok', R5(M.M[0]));
          end
          else if FnName = 'apply_color' then
          begin
            M := MatFromSpec(Args.Strings[0], Args.Floats[1]);
            CP.R := Args.Floats[2];
            CP.G := Args.Floats[3];
            CP.B := Args.Floats[4];
            CP.A := Args.Floats[5];
            CP := ColorMatrixApplyColor(M, CP);
            Rgba[0] := CP.R; Rgba[1] := CP.G; Rgba[2] := CP.B; Rgba[3] := CP.A;
            OutObj.Add('ok', R5Arr(Rgba));
          end
          else if FnName = 'apply_premul' then
          begin
            M := ColorMatrixSaturate(Args.Floats[0]);
            M := ColorMatrixThen(M, ColorMatrixInvert(Args.Floats[1]));
            M := ColorMatrixThen(M, ColorMatrixOpacity(Args.Floats[2]));
            Rgba := ArgsToRgba(Args, 3);
            Out := ColorMatrixApplyPremul(M, Rgba, Args.Items[7].AsBoolean);
            OutObj.Add('ok', R5Arr(Out));
          end
          else if FnName = 'apply_rgba_u8' then
          begin
            M := MatFromSpec(Args.Strings[0], Args.Floats[1]);
            SetLength(Pixels, Args.Count - 2);
            for J := 0 to High(Pixels) do
              Pixels[J] := Trunc(Args.Items[J + 2].AsFloat);
            ColorMatrixApplyRgbaU8(M, Pixels);
            Arr := TJSONArray.Create;
            for J := 0 to High(Pixels) do Arr.Add(Pixels[J]);
            OutObj.Add('ok', Arr);
          end
          else if FnName = 'apply_bgra_u8' then
          begin
            M := MatFromSpec(Args.Strings[0], Args.Floats[1]);
            SetLength(Pixels, Args.Count - 2);
            for J := 0 to High(Pixels) do
              Pixels[J] := Trunc(Args.Items[J + 2].AsFloat);
            ColorMatrixApplyBgraPremulU8(M, Pixels);
            Arr := TJSONArray.Create;
            for J := 0 to High(Pixels) do Arr.Add(Pixels[J]);
            OutObj.Add('ok', Arr);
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