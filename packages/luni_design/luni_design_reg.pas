unit luni_design_reg;

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Classes, SysUtils, LazarusPackageIntf, luni_component_base, luni_form, luni_panel,
  luni_button, luni_label, luni_edit_control, luni_control_editor, luni_ide_wizard;

procedure Register;
begin
  RegisterComponents('Luni Standard', [TLuniForm, TLuniButton, TLuniLabel, TLuniEdit]);
  RegisterComponents('Luni Containers', [TLuniPanel]);
  luni_control_editor.Register;
  RegisterLuniProjectWizard;
end;

end.