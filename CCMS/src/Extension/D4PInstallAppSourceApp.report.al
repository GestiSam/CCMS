namespace D4P.CCMS.Extension;

using D4P.CCMS.Environment;

report 62001 "D4P Install AppSource App"
{
    ApplicationArea = All;
    Caption = 'Install AppSource App';
    UsageCategory = Tasks;
    ProcessingOnly = true;
    ToolTip = 'Install an AppSource app on the selected environments.';

    dataset
    {
        dataitem(BCEnvironment; "D4P BC Environment")
        {
            RequestFilterFields = "Customer No.", "Tenant ID", Type, Name;

            trigger OnPreDataItem()
            begin
                TotalCount := Count();
                if GuiAllowed then begin
                    ProgressDialog.Open(ProcessingMsg);
                    ProgressDialog.Update(2, TotalCount);
                end;
            end;

            trigger OnAfterGetRecord()
            var
                EnvironmentMgt: Codeunit "D4P BC Environment Mgt";
                ErrorMessage: Text;
            begin
                ProcessedCount += 1;
                if GuiAllowed then begin
                    ProgressDialog.Update(1, ProcessedCount);
                    ProgressDialog.Update(3, Name);
                end;

                if State <> 'Active' then begin
                    SkippedCount += 1;
                    exit;
                end;

                if EnvironmentMgt.InstallAppSourceApp(BCEnvironment, AppId, TargetVersion, LanguageId, UseEnvironmentUpdateWindow, InstallDependencies, ErrorMessage) then
                    ScheduledCount += 1
                else begin
                    FailedCount += 1;
                    FailureDetails += StrSubstNo(FailureLineTxt, Name, ErrorMessage);
                end;
            end;

            trigger OnPostDataItem()
            begin
                if GuiAllowed then
                    ProgressDialog.Close();
            end;
        }
    }

    requestpage
    {
        layout
        {
            area(Content)
            {
                group(App)
                {
                    Caption = 'App';
                    field(AppIdField; AppId)
                    {
                        ApplicationArea = All;
                        Caption = 'App ID';
                        ToolTip = 'Specifies the ID of the AppSource app to install. Use the lookup to select an app that is already installed in another environment.';

                        trigger OnLookup(var Text: Text): Boolean
                        var
                            InstalledApp: Record "D4P BC Installed App";
                            InstalledAppsList: Page "D4P BC Installed Apps List";
                        begin
                            InstalledApp.SetRange("App Type", Enum::"D4P App Type"::Global);
                            InstalledApp.SetFilter("App Publisher", '<>%1', 'Microsoft');
                            InstalledAppsList.SetTableView(InstalledApp);
                            InstalledAppsList.LookupMode(true);
                            if InstalledAppsList.RunModal() <> Action::LookupOK then
                                exit(false);

                            InstalledAppsList.GetRecord(InstalledApp);
                            AppId := InstalledApp."App ID";
                            AppName := InstalledApp."App Name";
                            Text := Format(AppId);
                            exit(true);
                        end;

                        trigger OnValidate()
                        begin
                            AppName := '';
                        end;
                    }
                    field(AppNameField; AppName)
                    {
                        ApplicationArea = All;
                        Caption = 'App Name';
                        Editable = false;
                        ToolTip = 'Specifies the name of the app selected through the lookup.';
                    }
                    field(TargetVersionField; TargetVersion)
                    {
                        ApplicationArea = All;
                        Caption = 'Target Version';
                        ToolTip = 'Specifies the app version to install. Leave blank to install the latest available version.';
                    }
                    field(LanguageIdField; LanguageId)
                    {
                        ApplicationArea = All;
                        Caption = 'Language';
                        ToolTip = 'Specifies the language code of the app installation, for example en-US. Leave blank to use the default.';
                    }
                }
                group(Options)
                {
                    Caption = 'Options';
                    field(UseEnvironmentUpdateWindowField; UseEnvironmentUpdateWindow)
                    {
                        ApplicationArea = All;
                        Caption = 'Use Environment Update Window';
                        ToolTip = 'Specifies whether the installation is scheduled to run during the environment update window instead of immediately.';
                    }
                    field(InstallDependenciesField; InstallDependencies)
                    {
                        ApplicationArea = All;
                        Caption = 'Install or Update Dependencies';
                        ToolTip = 'Specifies whether app dependencies are installed or updated automatically.';
                    }
                    field(AcceptIsvEulaField; AcceptIsvEula)
                    {
                        ApplicationArea = All;
                        Caption = 'Accept ISV EULA and Terms';
                        ToolTip = 'Specifies that you accept the app provider''s end-user license agreement, terms of use, and privacy policy, and the Microsoft Marketplace terms. Required to install the app.';
                    }
                }
            }
        }

        trigger OnOpenPage()
        begin
            InstallDependencies := true;
        end;
    }

    trigger OnPreReport()
    var
        AppIdRequiredErr: Label 'Specify the ID of the app to install.';
        EulaNotAcceptedErr: Label 'You must accept the ISV EULA and terms to install the app.';
    begin
        if IsNullGuid(AppId) then
            Error(AppIdRequiredErr);
        if not AcceptIsvEula then
            Error(EulaNotAcceptedErr);
    end;

    trigger OnPostReport()
    var
        SummaryMsg: Label 'Install requests scheduled: %1\Failed: %2\Skipped (not active): %3', Comment = '%1 = Scheduled count, %2 = Failed count, %3 = Skipped count';
        FailuresMsg: Label '%1\\Failures:%2', Comment = '%1 = Summary, %2 = Failure details';
        Summary: Text;
    begin
        if not GuiAllowed then
            exit;

        Summary := StrSubstNo(SummaryMsg, ScheduledCount, FailedCount, SkippedCount);
        if FailedCount > 0 then
            Message(FailuresMsg, Summary, FailureDetails)
        else
            Message('%1', Summary);
    end;

    var
        ProgressDialog: Dialog;
        AppId: Guid;
        AcceptIsvEula: Boolean;
        InstallDependencies: Boolean;
        UseEnvironmentUpdateWindow: Boolean;
        FailedCount: Integer;
        ProcessedCount: Integer;
        ScheduledCount: Integer;
        SkippedCount: Integer;
        TotalCount: Integer;
        AppName: Text[250];
        LanguageId: Text[10];
        TargetVersion: Text[50];
        FailureDetails: Text;
        FailureLineTxt: Label '\%1: %2', Comment = '%1 = Environment Name, %2 = Error message';
        ProcessingMsg: Label 'Installing app on environment #1#### of #2####\Environment: #3####################', Comment = '%1 - Processed count, %2 - Total count, %3 - Environment name';
}
