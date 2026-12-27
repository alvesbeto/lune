unit luni_control_editor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, ComponentEditors, Dialogs, Forms, LazarusIDEIntf, luni_component_base,
  luni_form, luni_design_canvas, luni_fm_stream;

type
  TLuniControlEditor = class(TComponentEditor)
  public
    procedure Edit; override;
    function GetVerb(Index: Integer): string; override;
    function GetVerbCount: Integer; override;
    procedure ExecuteVerb(Index: Integer); override;
  end;

  TLuniFormEditor = class(TLuniControlEditor)
  public
    function GetVerb(Index: Integer): string; override;
    function GetVerbCount: Integer; override;
    procedure ExecuteVerb(Index: Integer); override;
  end;

procedure Register;

implementation

procedure TLuniControlEditor.Edit;
begin
end;

function TLuniControlEditor.GetVerbCount: Integer;
begin
  Result := 2;
end;

function TLuniControlEditor.GetVerb(Index: Integer): string;
begin
  case Index of
    0: Result := 'Snap position to 8px grid';
    1: Result := 'Open Luni design canvas';
  else
    Result := '';
  end;
end;

procedure TLuniControlEditor.ExecuteVerb(Index: Integer);
var
  C: TLuniControl;
begin
  if not (Component is TLuniControl) then
    Exit;
  C := TLuniControl(Component);
  if Index = 0 then
  begin
    C.Left := (C.Left div 8) * 8;
    C.Top := (C.Top div 8) * 8;
    Designer.Modified;
  end
  else if Index = 1 then
  begin
    if Component is TLuniForm then
      ShowLuniDesignCanvas(TLuniForm(Component), Designer)
    else
    begin
      while (C <> nil) and not (C is TLuniForm) do
        if C.Owner is TLuniControl then
          C := TLuniControl(C.Owner)
        else
          Break;
      if C is TLuniForm then
        ShowLuniDesignCanvas(TLuniForm(C), Designer);
    end;
  end;
end;

function TLuniFormEditor.GetVerbCount: Integer;
begin
  Result := 3;
end;

function TLuniFormEditor.GetVerb(Index: Integer): string;
begin
  case Index of
    0: Result := inherited GetVerb(0);
    1: Result := inherited GetVerb(1);
    2: Result := 'Save companion .lunefm';
  else
    Result := '';
  end;
end;

procedure TLuniFormEditor.ExecuteVerb(Index: Integer);
var
  F: TLuniForm;
  Path: string;
begin
  if Index < 2 then
  begin
    inherited ExecuteVerb(Index);
    Exit;
  end;
  if not (Component is TLuniForm) then
    Exit;
  F := TLuniForm(Component);
  Path := '';
  if (LazarusIDE <> nil) and (LazarusIDE.ActiveProject <> nil) then
    Path := IncludeTrailingPathDelimiter(LazarusIDE.ActiveProject.ProjectDirectory)
      + F.Name + '.lunefm';
  if Path = '' then
    Path := F.Name + '.lunefm';
  SaveLunefmFile(F, Path);
  MessageDlg('Saved ' + Path, mtInformation, [mbOK], 0);
end;

procedure Register;
begin
  RegisterComponentEditor(TLuniControl, TLuniControlEditor);
  RegisterComponentEditor(TLuniForm, TLuniFormEditor);
end;

end.
