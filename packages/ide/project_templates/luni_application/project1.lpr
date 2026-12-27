program project1;

{$mode objfpc}{$H+}

uses
  luni,
  luni_form,
  Unit1;

var
  Form1: TMainForm;

begin
  Form1 := TMainForm.Create(nil);
  try
    Form1.Show;
    // Native loop: TLuniRuntime + platform host (Spec 11 P2)
  finally
    Form1.Free;
  end;
end.