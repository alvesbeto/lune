program harness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, port;

function R5(V: Double): Double;
var
  Scale: Double;
begin
  Scale := 100000.0;
  Result := Round(V * Scale) / Scale;
  if Abs(Result) < 1e-9 then
    Result := 0.0;
end;

function BoxToArr(const B: TBoxLayout): TJSONArray;
begin
  Result := TJSONArray.Create;
  Result.Add(R5(B.X));
  Result.Add(R5(B.Y));
  Result.Add(R5(B.W));
  Result.Add(R5(B.H));
end;

var
  SL: TStringList;
  I: Integer;
  Line, FnName: string;
  Data: TJSONData;
  Obj, OutObj, ResObj: TJSONObject;
  Args: TJSONArray;
  Store: TLuniLayoutStore;
  RootId, C0, C1: TSlotId;
  St, CSt: TCompactStyle;
begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, 'usage: harness <cases.jsonl>');
    Halt(2);
  end;
  Store := TLuniLayoutStore.Create;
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
          Store.Clear;
          if FnName = 'flex_col_center' then
          begin
            CSt := DefaultCompactStyle;
            CSt.Width := DimPoints(Args.Floats[3]);
            CSt.Height := DimPoints(Args.Floats[4]);
            C0 := Store.NewLeaf(CSt);
            CSt := DefaultCompactStyle;
            CSt.Width := DimPoints(Args.Floats[5]);
            CSt.Height := DimPoints(Args.Floats[6]);
            C1 := Store.NewLeaf(CSt);

            St := DefaultCompactStyle;
            St.FlexDirection := fdColumn;
            St.JustifyContent := jmCenter;
            St.AlignItems := amCenter;
            St.GapRow := Args.Floats[2];
            St.Width := DimPoints(Args.Floats[0]);
            St.Height := DimPoints(Args.Floats[1]);
            RootId := Store.NewWithChildren(St, [C0, C1]);
            Store.ComputeLayout(RootId, Args.Floats[0], Args.Floats[1]);

            ResObj := TJSONObject.Create;
            ResObj.Add('c0', BoxToArr(Store.GetLayout(C0)));
            ResObj.Add('c1', BoxToArr(Store.GetLayout(C1)));
            OutObj.Add('ok', ResObj);
          end
          else if FnName = 'flex_row_grow' then
          begin
            CSt := DefaultCompactStyle;
            CSt.FlexGrow := Args.Floats[4];
            C0 := Store.NewLeaf(CSt);
            CSt := DefaultCompactStyle;
            CSt.FlexGrow := Args.Floats[5];
            C1 := Store.NewLeaf(CSt);

            St := DefaultCompactStyle;
            St.FlexDirection := fdRow;
            St.Padding := EdgesAll(Args.Floats[2]);
            St.GapCol := Args.Floats[3];
            St.Width := DimPoints(Args.Floats[0]);
            St.Height := DimPoints(Args.Floats[1]);
            RootId := Store.NewWithChildren(St, [C0, C1]);
            Store.ComputeLayout(RootId, Args.Floats[0], Args.Floats[1]);

            ResObj := TJSONObject.Create;
            ResObj.Add('c0', BoxToArr(Store.GetLayout(C0)));
            ResObj.Add('c1', BoxToArr(Store.GetLayout(C1)));
            OutObj.Add('ok', ResObj);
          end
          else if FnName = 'flex_absolute' then
          begin
            CSt := DefaultCompactStyle;
            CSt.Position := pmAbsolute;
            CSt.Inset.Left := Args.Floats[2];
            CSt.HasInsetLeft := True;
            CSt.Inset.Top := Args.Floats[3];
            CSt.HasInsetTop := True;
            CSt.Width := DimPoints(Args.Floats[4]);
            CSt.Height := DimPoints(Args.Floats[5]);
            C0 := Store.NewLeaf(CSt);

            St := DefaultCompactStyle;
            St.Width := DimPoints(Args.Floats[0]);
            St.Height := DimPoints(Args.Floats[1]);
            RootId := Store.NewWithChildren(St, [C0]);
            Store.ComputeLayout(RootId, Args.Floats[0], Args.Floats[1]);

            OutObj.Add('ok', BoxToArr(Store.GetLayout(C0)));
          end;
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
    Store.Free;
  end;
end.
