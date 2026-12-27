unit luni_ide_wizard;

{$mode objfpc}{$H+}

{ Lazarus project wizard: Luni Application (vs stock LCL Application). Spec 11 P2. }

interface

procedure RegisterLuniProjectWizard;

implementation

uses
  SysUtils, Classes, Controls, Forms, Dialogs, FileUtil, LazIDEIntf, ProjectIntf;

type
  TLuniApplicationDescriptor = class(TProjectDescriptor)
  private
    FDestDir: string;
  public
    constructor Create; override;
    function GetLocalizedName: string; override;
    function GetLocalizedDescription: string; override;
  protected
    function DoInitDescriptor: TModalResult; override;
  public
    function CreateStartFiles(AProject: TLazProject): TModalResult; override;
  end;

function TemplateRoot: string;
var
  HomeDir: string;
begin
  HomeDir := GetEnvironmentVariable('HOME');
  if HomeDir <> '' then begin
    Result := ExpandFileName(IncludeTrailingPathDelimiter(HomeDir)
      + '.lazarus/project_templates/luni_application/');
    if DirectoryExists(Result) then
      Exit;
  end;
  Result := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(GetModuleName(0)))
    + '../ide/project_templates/luni_application/');
  if DirectoryExists(Result) then
    Exit;
  Result := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(GetModuleName(0)))
    + '../../packages/ide/project_templates/luni_application/');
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
    pfUseDefaultCompilerOptions];
end;

function TLuniApplicationDescriptor.GetLocalizedName: string;
begin
  Result := 'Luni Application';
end;

function TLuniApplicationDescriptor.GetLocalizedDescription: string;
begin
  Result := 'Native Luni UI (no LCL in the executable). Uses .lunefm and RunLuniForm.';
end;

function TLuniApplicationDescriptor.DoInitDescriptor: TModalResult;
var
  Dir, Src: string;
begin
  Result := mrCancel;
  FDestDir := '';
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
  FDestDir := IncludeTrailingPathDelimiter(Dir);
  Result := mrOK;
end;

function TLuniApplicationDescriptor.CreateStartFiles(AProject: TLazProject): TModalResult;
begin
  Result := mrOK;
  if (FDestDir = '') or (LazarusIDE = nil) then
    Exit;
  Result := LazarusIDE.DoOpenProjectFile(FDestDir + 'project1.lpi', []);
end;

procedure RegisterLuniProjectWizard;
begin
  RegisterProjectDescriptor(TLuniApplicationDescriptor.Create);
end;

end.