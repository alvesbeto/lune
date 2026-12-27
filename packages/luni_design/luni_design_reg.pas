unit luni_design_reg;

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Classes, SysUtils, LazarusPackageIntf, luni_component_base, luni_form, luni_panel,
  luni_button, luni_control_editor;

procedure Register;
begin
  RegisterComponents('Luni Standard', [TLuniForm, TLuniButton]);
  RegisterComponents('Luni Containers', [TLuniPanel]);
  luni_control_editor.Register;
end;

end.