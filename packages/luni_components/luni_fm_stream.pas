unit luni_fm_stream;

{$mode objfpc}{$H+}

{ Reader/writer for .lunefm (Luni form stream). Subset of LFM syntax; zero LCL. Spec 11 P2. }

interface

uses
  Classes, SysUtils, luni_component_base, luni_form, luni_panel, luni_button, luni_label, luni_edit_control;

function LoadLunefmFromStream(AOwner: TComponent; S: TStream): TLuniForm;
function LoadLunefmFile(AOwner: TComponent; const Path: string): TLuniForm;
procedure SaveLunefmToStream(Root: TLuniForm; S: TStream);
procedure SaveLunefmFile(Root: TLuniForm; const Path: string);

implementation

uses
  Math;

function TrimQuotes(const S: string): string;
begin
  Result := Trim(S);
  if (Length(Result) >= 2) and (Result[1] = '''') and (Result[Length(Result)] = '''') then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

function ParseIntProp(const Value: string): Integer;
begin
  Result := StrToIntDef(Trim(Value), 0);
end;

function ParseBoolProp(const Value: string): Boolean;
var
  V: string;
begin
  V := LowerCase(Trim(Value));
  Result := (V = 'true') or (V = '1');
end;

function CreateControlByClass(AOwner: TComponent; const AClassName, AName: string): TLuniControl;
begin
  if SameText(AClassName, 'TLuniForm') then
    Result := TLuniForm(AOwner)
  else if SameText(AClassName, 'TLuniPanel') then
    Result := TLuniPanel.Create(AOwner)
  else if SameText(AClassName, 'TLuniButton') then
    Result := TLuniButton.Create(AOwner)
  else if SameText(AClassName, 'TLuniLabel') then
    Result := TLuniLabel.Create(AOwner)
  else if SameText(AClassName, 'TLuniEdit') then
    Result := TLuniEdit.Create(AOwner)
  else
    raise Exception.CreateFmt('Unsupported class in .lunefm: %s', [AClassName]);
  if not (Result is TLuniForm) then
    Result.Name := AName;
end;

procedure ApplyProperty(C: TLuniControl; const Key, Value: string);
begin
  if SameText(Key, 'Left') then C.Left := ParseIntProp(Value)
  else if SameText(Key, 'Top') then C.Top := ParseIntProp(Value)
  else if SameText(Key, 'Width') then C.Width := ParseIntProp(Value)
  else if SameText(Key, 'Height') then C.Height := ParseIntProp(Value)
  else if SameText(Key, 'Visible') then C.Visible := ParseBoolProp(Value)
  else if SameText(Key, 'Enabled') then C.Enabled := ParseBoolProp(Value)
  else if C is TLuniForm then
  begin
    if SameText(Key, 'Caption') then
      TLuniForm(C).Caption := TrimQuotes(Value);
  end
  else if C is TLuniButton then
  begin
    if SameText(Key, 'Caption') then
      TLuniButton(C).Caption := TrimQuotes(Value);
  end
  else if C is TLuniLabel then
  begin
    if SameText(Key, 'Caption') then
      TLuniLabel(C).Caption := TrimQuotes(Value);
  end
  else if C is TLuniEdit then
  begin
    if SameText(Key, 'Text') then
      TLuniEdit(C).Text := TrimQuotes(Value);
  end;
end;

function LoadLunefmFromStream(AOwner: TComponent; S: TStream): TLuniForm;
var
  SL: TStringList;
  I, Depth: Integer;
  Line, Key, Val, ObjName, Cls: string;
  Eq: Integer;
  Stack: array of TLuniControl;
  Cur: TLuniControl;
begin
  Result := nil;
  SL := TStringList.Create;
  try
    SL.LoadFromStream(S);
    SetLength(Stack, 0);
    Depth := 0;
    for I := 0 to SL.Count - 1 do
    begin
      Line := Trim(SL[I]);
      if Line = '' then
        Continue;
      if SameText(Line, 'end') or SameText(Line, 'end.') then
      begin
        Dec(Depth);
        if Depth >= 0 then
          SetLength(Stack, Depth + 1);
        Continue;
      end;
      if Pos('object ', LowerCase(Line)) = 1 then
      begin
        ObjName := Trim(Copy(Line, 8, Pos(':', Line) - 8));
        Cls := Trim(Copy(Line, Pos(':', Line) + 1, MaxInt));
        if Pos(' ', Cls) > 0 then
          Cls := Copy(Cls, 1, Pos(' ', Cls) - 1);
        if Depth = 0 then
        begin
          if not (AOwner is TLuniForm) then
            raise Exception.Create('Root .lunefm owner must be TLuniForm');
          Cur := TLuniForm(AOwner);
          Cur.Name := ObjName;
          Result := TLuniForm(Cur);
        end
        else
          Cur := CreateControlByClass(Stack[Depth - 1], Cls, ObjName);
        SetLength(Stack, Depth + 1);
        Stack[Depth] := Cur;
        Inc(Depth);
        Continue;
      end;
      if Depth = 0 then
        Continue;
      Cur := Stack[Depth - 1];
      Eq := Pos('=', Line);
      if Eq <= 0 then
        Continue;
      Key := Trim(Copy(Line, 1, Eq - 1));
      Val := Trim(Copy(Line, Eq + 1, MaxInt));
      ApplyProperty(Cur, Key, Val);
    end;
  finally
    SL.Free;
  end;
end;

function LoadLunefmFile(AOwner: TComponent; const Path: string): TLuniForm;
var
  FS: TFileStream;
begin
  FS := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Result := LoadLunefmFromStream(AOwner, FS);
  finally
    FS.Free;
  end;
end;

procedure WriteIndent(SL: TStringList; Depth: Integer; const L: string);
var
  Ind: string;
begin
  Ind := StringOfChar(' ', Depth * 2);
  SL.Add(Ind + L);
end;

procedure SaveControlTree(SL: TStringList; C: TLuniControl; Depth: Integer);
var
  I: Integer;
  Child: TComponent;
begin
  if C is TLuniForm then
    WriteIndent(SL, Depth, Format('object %s: TLuniForm', [C.Name]))
  else if C is TLuniPanel then
    WriteIndent(SL, Depth, Format('object %s: TLuniPanel', [C.Name]))
  else if C is TLuniButton then
    WriteIndent(SL, Depth, Format('object %s: TLuniButton', [C.Name]))
  else if C is TLuniLabel then
    WriteIndent(SL, Depth, Format('object %s: TLuniLabel', [C.Name]))
  else if C is TLuniEdit then
    WriteIndent(SL, Depth, Format('object %s: TLuniEdit', [C.Name]))
  else
    Exit;
  WriteIndent(SL, Depth + 1, Format('Left = %d', [C.Left]));
  WriteIndent(SL, Depth + 1, Format('Top = %d', [C.Top]));
  WriteIndent(SL, Depth + 1, Format('Width = %d', [C.Width]));
  WriteIndent(SL, Depth + 1, Format('Height = %d', [C.Height]));
  if not C.Visible then
    WriteIndent(SL, Depth + 1, 'Visible = False');
  if not C.Enabled then
    WriteIndent(SL, Depth + 1, 'Enabled = False');
  if C is TLuniForm then
  begin
    if TLuniForm(C).Caption <> '' then
      WriteIndent(SL, Depth + 1, Format('Caption = ''%s''', [TLuniForm(C).Caption]));
  end
  else if C is TLuniButton then
  begin
    if TLuniButton(C).Caption <> '' then
      WriteIndent(SL, Depth + 1, Format('Caption = ''%s''', [TLuniButton(C).Caption]));
  end
  else if C is TLuniLabel then
  begin
    if TLuniLabel(C).Caption <> '' then
      WriteIndent(SL, Depth + 1, Format('Caption = ''%s''', [TLuniLabel(C).Caption]));
  end
  else if C is TLuniEdit then
  begin
    if TLuniEdit(C).Text <> '' then
      WriteIndent(SL, Depth + 1, Format('Text = ''%s''', [TLuniEdit(C).Text]));
  end;
  for I := 0 to C.ComponentCount - 1 do
  begin
    Child := C.Components[I];
    if (Child is TLuniControl) and (Child <> C) and (Child.Owner = C) then
      SaveControlTree(SL, TLuniControl(Child), Depth + 1);
  end;
  WriteIndent(SL, Depth, 'end');
end;

procedure SaveLunefmToStream(Root: TLuniForm; S: TStream);
var
  SL: TStringList;
begin
  if Root = nil then
    raise Exception.Create('SaveLunefm: root is nil');
  SL := TStringList.Create;
  try
    SaveControlTree(SL, Root, 0);
    SL.SaveToStream(S);
  finally
    SL.Free;
  end;
end;

procedure SaveLunefmFile(Root: TLuniForm; const Path: string);
var
  FS: TFileStream;
begin
  FS := TFileStream.Create(Path, fmCreate);
  try
    SaveLunefmToStream(Root, FS);
  finally
    FS.Free;
  end;
end;

end.