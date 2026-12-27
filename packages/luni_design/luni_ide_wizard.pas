unit luni_ide_wizard;

{$mode objfpc}{$H+}

{ Lazarus project wizard: Luni Application (vs stock LCL Application). Spec 11 P2. }

interface

procedure RegisterLuniProjectWizard;

implementation

uses
  SysUtils, Classes, Forms, Dialogs, FileUtil, LazarusIDEIntf, IDEIntf, ProjectIntf,
  ProjectDescriptors;

type
  TLuniApplicationDescriptor = class(TProjectDescriptor)
  public
    constructor Create; override;
    function GetGroup: string; override;
    function GetLocalizedName: string; override;
    function GetDescription: string; override;
    function InitProject: TModalResult; override;
  end;

function TemplateRoot: string;
begin
  Result := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(GetModuleName(False)))
    + '../../../ide/project_templates/luni_application/');
  if not DirectoryExists(Result) then
    Result := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(GetModuleName(True)))
      + '../../../packages/ide/project_templates/luni_application/');
end;

procedure CopyTemplate(const DestDir, SrcDir: string);
var
  SR: TSearchRec;
  SrcFile, DestFile: string;
begin
  ForceDirectories(DestDir);
  if FindFirst(IncludeTrailingPathDelimiter(SrcDir) + '*', $3F, SR) = 0 then
  repeat
    if (SR.Name = '.') or (SR.Name = '..') then
      Continue;
    if (SR.Attr and faDirectory) <> 0 then
      Continue;
    SrcFile := IncludeTrailingPathDelimiter(SrcDir) + SR.Name;
    DestFile := IncludeTrailingPathDelimiter(DestDir) + SR.Name;
    CopyFile(SrcFile, DestFile);
  until FindNext(SR) <> 0;
  FindClose(SR);
end;

constructor TLuniApplicationDescriptor.Create;
begin
  inherited Create;
  Name := 'LuniApplicationProject';
  Flags := [pfMainUnitHasCreateFormStatements, pfMainUnitHasTitleStatement,
    pfUseFlags, pfEditorShowsFlags];
end;

function TLuniApplicationDescriptor.GetGroup: string;
begin
  Result := 'Luni';
end;

function TLuniApplicationDescriptor.GetLocalizedName: string;
begin
  Result := 'Luni Application';
end;

function TLuniApplicationDescriptor.GetDescription: string;
begin
  Result := 'Native Luni UI (no LCL in the executable). Uses .lunefm and RunLuniForm.';
end;

function TLuniApplicationDescriptor.InitProject: TModalResult;
var
  Dir, Src: string;
begin
  Result := mrCancel;
  if MessageDlg(
    'Luni Application uses native Luni UI (.lunefm, no LCL in the executable).'#13#10 +
    'For a classic Lazarus LCL project, cancel and choose File → New Project → Application.',
    mtConfirmation, [mbOK, mbCancel], 0) <> mrOK then
    Exit;
  Src := TemplateRoot;
  if not DirectoryExists(Src) then
  begin
    MessageDlg('Luni template folder not found: ' + Src, mtError, [mbOK], 0);
    Exit;
  end;
  Dir := '';
  if not InputQuery('Luni Application', 'Create project in folder:', Dir) then
    Exit;
  Dir := ExpandFileName(Dir);
  if not ForceDirectories(Dir) then
  begin
    MessageDlg('Cannot create directory: ' + Dir, mtError, [mbOK], 0);
    Exit;
  end;
  CopyTemplate(Dir, Src);
  if LazarusIDE <> nil then
    LazarusIDE.OpenProject(IncludeTrailingPathDelimiter(Dir) + 'project1.lpi', []);
  Result := mrOK;
end;

procedure RegisterLuniProjectWizard;
begin
  RegisterProjectDescriptor(TLuniApplicationDescriptor);
end;

end.