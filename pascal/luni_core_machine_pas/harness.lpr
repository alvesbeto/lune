program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

procedure ParseEffectsTag(const Tag: string; const Args: TJSONArray; StartIdx: Integer;
  out E: TEffects);
var
  I: Integer;
begin
  EffectsInitNone(E);
  if Tag = 'none' then Exit;
  if Tag = 'one' then
  begin
    E.Kind := ekOne;
    E.A := Args.Integers[StartIdx];
    Exit;
  end;
  if Tag = 'two' then
  begin
    E.Kind := ekTwo;
    E.A := Args.Integers[StartIdx];
    E.B := Args.Integers[StartIdx + 1];
    Exit;
  end;
  if Tag = 'many_empty' then
  begin
    E.Kind := ekMany;
    SetLength(E.Many, 0);
    Exit;
  end;
  if Tag = 'many' then
  begin
    E.Kind := ekMany;
    SetLength(E.Many, Args.Count - StartIdx);
    for I := StartIdx to Args.Count - 1 do
      E.Many[I - StartIdx] := Args.Integers[I];
  end;
end;

function IntArrToJson(const V: TIntDynArray): TJSONArray;
var
  I: Integer;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(V) do
    Result.Add(V[I]);
end;

var
  SL: TStringList;
  I, J: Integer;
  Line, FnName, Tag: string;
  Data: TJSONData;
  Obj, OutObj, ResObj: TJSONObject;
  Args: TJSONArray;
  S: TLuniSeq;
  E: TEffects;
  Collected: TIntDynArray;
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
          if FnName = 'seq_next' then
          begin
            S.Value := LongWord(Trunc(Args.Items[0].AsFloat));
            OutObj.Add('ok', SeqNext(S));
          end
          else if FnName = 'seq_current' then
          begin
            S.Value := LongWord(Trunc(Args.Items[0].AsFloat));
            OutObj.Add('ok', SeqCurrent(S));
          end
          else if FnName = 'seq_wrap' then
          begin
            S.Value := LongWord(Trunc(Args.Items[0].AsFloat));
            OutObj.Add('ok', SeqNext(S));
          end
          else if FnName = 'effects_is_empty' then
          begin
            Tag := Args.Strings[0];
            ParseEffectsTag(Tag, Args, 1, E);
            OutObj.Add('ok', EffectsIsEmpty(E));
          end
          else if FnName = 'effects_collect' then
          begin
            Tag := Args.Strings[0];
            ParseEffectsTag(Tag, Args, 1, E);
            OutObj.Add('ok', IntArrToJson(EffectsCollect(E)));
          end
          else if FnName = 'effects_push_chain' then
          begin
            EffectsInitNone(E);
            for J := 0 to Args.Count - 1 do
              EffectsPush(E, Args.Integers[J]);
            OutObj.Add('ok', IntArrToJson(EffectsCollect(E)));
          end
          else if FnName = 'effects_drained_then_push' then
          begin
            EffectsInitNone(E);
            EffectsPush(E, 1);
            EffectsPush(E, 2);
            EffectsPush(E, 3);
            EffectsClearMany(E);
            ResObj := TJSONObject.Create;
            ResObj.Add('cleared_empty', EffectsIsEmpty(E));
            EffectsPush(E, 4);
            ResObj.Add('after_push_empty', EffectsIsEmpty(E));
            ResObj.Add('final', IntArrToJson(EffectsCollect(E)));
            OutObj.Add('ok', ResObj);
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