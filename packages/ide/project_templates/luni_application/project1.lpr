program project1;

{$mode objfpc}{$H+}

uses
  SysUtils,
  luni_form,
  luni_form_runtime,
  Unit1;

var
  Form1: TMainForm;

begin
  Form1 := TMainForm.Create(nil);
  try
    RunLuniForm(Form1);
  finally
    Form1.Free;
  end;
end.