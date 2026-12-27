unit luni_control_editor;

{$mode objfpc}{$H+}

{ Minimal Lazarus component editor helpers for Luni controls (Spec 11 P1). }

interface

uses
  Classes, SysUtils, ComponentEditors, luni_component_base;

type
  TLuniControlEditor = class(TComponentEditor)
  public
    procedure Edit; override;
    function GetVerb(Index: Integer): string; override;
    function GetVerbCount: Integer; override;
    procedure ExecuteVerb(Index: Integer); override;
  end;

procedure Register;

implementation

uses
  Forms, luni_form, luni_panel, luni_button;

procedure TLuniControlEditor.Edit;
begin
  // Default object inspector; no custom form yet (P2).
end;

function TLuniControlEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TLuniControlEditor.GetVerb(Index: Integer): string;
begin
  if Index = 0 then
    Result := 'Snap position to 8px grid'
  else
    Result := '';
end;

procedure TLuniControlEditor.ExecuteVerb(Index: Integer);
var
  C: TLuniControl;
begin
  if Index <> 0 then
    Exit;
  if not (Component is TLuniControl) then
    Exit;
  C := TLuniControl(Component);
  C.Left := (C.Left div 8) * 8;
  C.Top := (C.Top div 8) * 8;
  Designer.Modified;
end;

procedure Register;
begin
  RegisterComponentEditor(TLuniControl, TLuniControlEditor);
end;

end.