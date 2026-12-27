{ Lazarus package driver for LuniDesign. }

unit luni_design;

{$mode objfpc}{$H+}

{$warn 5023 off : no warning about unused units}

interface

uses
  Classes, SysUtils, LazarusPackageIntf, luni_design_reg, luni_control_editor,
  luni_design_canvas, luni_ide_wizard;

implementation

procedure Register;
begin
  luni_design_reg.Register;
end;

initialization
  RegisterPackage;
end.