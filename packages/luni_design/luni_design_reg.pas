unit luni_design_reg;

{$mode objfpc}{$H+}

interface

procedure Register;

implementation

uses
  Classes, SysUtils, LazarusPackageIntf, luni_component_base, luni_form, luni_panel,
  luni_button;

procedure Register;
begin
  RegisterComponents('Luni Standard', [TLuniForm, TLuniButton]);
  RegisterComponents('Luni Containers', [TLuniPanel]);
end;

end.