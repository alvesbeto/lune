{ This file was automatically created by Lazarus. Do not edit!
  This source is only used to compile and install the package.
 }

unit luni_design;

{$warn 5023 off : no warning about unused units}
interface

uses
  luni_design_reg, luni_control_editor, luni_design_canvas, luni_ide_wizard, 
  LazarusPackageIntf;

implementation

procedure Register;
begin
  RegisterUnit('luni_design_reg', @luni_design_reg.Register);
end;

initialization
  RegisterPackage('LuniDesign', @Register);
end.
