namespace D4P.CCMS.Environment;

using D4P.CCMS.Backup;
using D4P.CCMS.Capacity;
using D4P.CCMS.Extension;
using D4P.CCMS.Features;
using D4P.CCMS.Operations;
using D4P.CCMS.Session;
using D4P.CCMS.Telemetry;
using D4P.CCMS.Tenant;

page 62003 "D4P BC Environment List"
{
    ApplicationArea = All;
    Caption = 'D365BC Environments';
    CardPageId = "D4P BC Environment Card";
    SourceTable = "D4P BC Environment";
    SourceTableView = sorting("Sorting Customer Name", Name);
    Editable = false;
    PageType = List;
    UsageCategory = Lists;
    PopulateAllFields = true;

    layout
    {
        area(Content)
        {
            repeater(GroupName)
            {
                FreezeColumn = Name;

                field("Customer No."; Rec."Customer No.")
                {
                }
                field("Customer Name"; Rec."Customer Name")
                {
                    DrillDown = false;
                }
                field("Tenant ID"; Rec."Tenant ID")
                {
                }
                field(Name; Rec.Name)
                {
                }
                field("Application Family"; Rec."Application Family")
                {
                }
                field(Type; Rec.Type)
                {
                }
                field(State; Rec.State)
                {
                    StyleExpr = StateStyleExpr;
                }
                field("Environment Version"; Rec."Environment Version")
                {
                }
                field("Current Version"; Rec."Current Version")
                {
                }
                field("Non-Microsoft Apps"; Rec."Non-Microsoft Apps")
                {
                    DrillDown = true;
                }
                field("GoGestisoft Installed"; Rec."GoGestisoft Installed")
                {
                    Caption = 'GoGestisoft';
                }
                field("GoReport Installed"; Rec."GoReport Installed")
                {
                    Caption = 'GoReport';
                }
                field("AMP Accelerator Installed"; Rec."AMP Accelerator Installed")
                {
                    Caption = 'AMP Accelerator';
                }
                field("Target Version"; Rec."Target Version")
                {
                    Editable = false;
                    Style = Favorable;
                    StyleExpr = true;
                }
                field("Available"; Rec."Available")
                {
                    Editable = false;
                    Style = Favorable;
                    StyleExpr = true;
                }
                field("Target Version Type"; Rec."Target Version Type")
                {
                    Editable = false;
                    Style = Favorable;
                    StyleExpr = true;
                }
                field("Selected DateTime"; Rec."Selected DateTime")
                {
                    Editable = false;
                    Style = Favorable;
                    StyleExpr = true;
                }
                field("Rollout Status"; Rec."Rollout Status")
                {
                    Editable = false;
                    Style = Favorable;
                    StyleExpr = true;
                }
                field("Friendly Name"; Rec."Friendly Name")
                {
                }
                field("Geo Name"; Rec."Geo Name")
                {
                }
                field("Created At"; Rec.SystemCreatedAt)
                {
                    Caption = 'Created At';
                    ToolTip = 'Specifies when the environment was added to the environment list.';
                }
                field("Web Client Login URL"; Rec."Web Client Login URL")
                {
                    ExtendedDatatype = URL;
                }
            }
        }
        area(FactBoxes)
        {
            part(InstalledApp; "D4P BC Installed Apps FactBox")
            {
                SubPageLink = "Customer No." = field("Customer No."),
                            "Tenant ID" = field("Tenant ID"),
                            "Environment Name" = field(Name);
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(GetEnvironments)
            {
                Caption = 'Get Environments for Selected Customer';
                Image = Refresh;
                ToolTip = 'Get the list of environments for the tenant on the selected customer row.';
                trigger OnAction()
                var
                    BCTenant: Record "D4P BC Tenant";
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                begin
                    if Rec."Customer No." = '' then
                        BCTenant.Get(Rec.GetFilter("Customer No."), Rec.GetFilter("Tenant ID"))
                    else
                        BCTenant.Get(Rec."Customer No.", Rec."Tenant ID");
                    EnvironmentManagement.GetEnvironments(BCTenant);
                end;
            }
            action(GetAllEnvironments)
            {
                Caption = 'Get All Environments';
                Image = Refresh;
                ToolTip = 'Get the list of environments for all tenants.';
                trigger OnAction()
                var
                    BCTenant: Record "D4P BC Tenant";
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    ProgressDialog: Dialog;
                    ProcessedCount: Integer;
                    FailedCount: Integer;
                    TotalCount: Integer;
                    ErrorMessage: Text;
                    ConfirmMsg: Label 'This will get environments for %1 tenant(s). Continue?', Comment = '%1 = Number of tenants';
                    NoTenantsMsg: Label 'No tenants to process.';
                    ProcessingMsg: Label 'Processing tenant #1#### of #2#### @3@@@@@@@@@@@@@@@@@@@@@@@@', Comment = '%1 = index, %2 = total tenants, %3 = Progress bar';
                    SuccessMsg: Label 'Successfully processed %1 tenant(s).', Comment = '%1 = Number of processed tenants';
                    CompletedWithErrorsMsg: Label 'Processed %1 of %2 tenant(s). %3 failed. Check the tenant list for errors.', Comment = '%1 = Successful tenants, %2 = Total tenants, %3 = Failed tenants';
                begin
                    BCTenant.Reset();
                    TotalCount := BCTenant.Count();

                    if TotalCount = 0 then
                        Error(NoTenantsMsg);

                    if not Confirm(ConfirmMsg, true, TotalCount) then
                        exit;

                    ProgressDialog.Open(ProcessingMsg);
                    if BCTenant.FindSet() then
                        repeat
                            ProcessedCount += 1;
                            ProgressDialog.Update(1, ProcessedCount);
                            ProgressDialog.Update(2, TotalCount);
                            ProgressDialog.Update(3, Round(ProcessedCount / TotalCount * 10000, 1));
                            if not EnvironmentManagement.GetEnvironmentsForTenant(BCTenant, ErrorMessage) then
                                FailedCount += 1;
                            Commit(); // Keep each tenant's result and fetch status even if a later tenant fails
                        until BCTenant.Next() = 0;

                    ProgressDialog.Close();
                    if FailedCount > 0 then
                        Message(CompletedWithErrorsMsg, ProcessedCount - FailedCount, ProcessedCount, FailedCount)
                    else
                        Message(SuccessMsg, ProcessedCount);
                    CurrPage.Update(false);
                end;
            }
            action(GetEnvironmentUpdateInfo)
            {
                Caption = 'Get All Updates';
                Image = UpdateDescription;
                ToolTip = 'Refresh the current version and update status for all environments in the current view.';
                trigger OnAction()
                var
                    BCEnvironment: Record "D4P BC Environment";
                begin
                    BCEnvironment.CopyFilters(Rec);
                    RefreshEnvironmentUpdates(BCEnvironment);
                end;
            }
            action(GetSelectedUpdates)
            {
                Caption = 'Get Selected Updates';
                Image = UpdateDescription;
                ToolTip = 'Refresh the current version and update status for the selected environments.';
                trigger OnAction()
                var
                    SelectedEnvironment: Record "D4P BC Environment";
                begin
                    CurrPage.SetSelectionFilter(SelectedEnvironment);
                    RefreshEnvironmentUpdates(SelectedEnvironment);
                end;
            }
            action(RescheduleUpdates)
            {
                Caption = 'Reschedule Selected Updates';
                Image = Timesheet;
                ToolTip = 'Select an update version and date to apply to all selected environments.';
                trigger OnAction()
                var
                    SelectedEnvironment: Record "D4P BC Environment";
                    FirstEnvironment: Record "D4P BC Environment";
                    TempAvailableUpdate: Record "D4P BC Available Update" temporary;
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    UpdateSelectionDialog: Page "D4P Update Selection Dialog";
                    SelectedDate: Date;
                    ExpectedMonth: Integer;
                    ExpectedYear: Integer;
                    TotalCount: Integer;
                    UpdateDateText: Text[30];
                    NoEnvironmentsSelectedErr: Label 'Select at least one environment.';
                    NoUpdatesAvailableErr: Label 'No updates available for the environment %1.', Comment = '%1 = Environment Name';
                    NoDateSelectedTxt: Label 'No date selected';
                    ApplyUpdateQst: Label 'Apply update version %1 with date %2 to all %3 selected environment(s)?', Comment = '%1 = Target version, %2 = Selected date, %3 = Number of selected environments';
                    TargetVersion: Text[100];
                begin
                    CurrPage.SetSelectionFilter(SelectedEnvironment);
                    TotalCount := SelectedEnvironment.Count();
                    if TotalCount = 0 then
                        Error(NoEnvironmentsSelectedErr);

                    if not SelectedEnvironment.FindFirst() then
                        exit;

                    FirstEnvironment := SelectedEnvironment;
                    EnvironmentManagement.GetAvailableUpdates(FirstEnvironment, TempAvailableUpdate, true);
                    if TempAvailableUpdate.IsEmpty() then
                        Error(NoUpdatesAvailableErr, FirstEnvironment.Name);

                    UpdateSelectionDialog.SetData(TempAvailableUpdate);
                    // The list is not editable, and a dialog opened from it would inherit that
                    UpdateSelectionDialog.Editable(true);
                    if UpdateSelectionDialog.RunModal() <> Action::OK then
                        exit;

                    UpdateSelectionDialog.GetSelectedVersion(TargetVersion, SelectedDate, ExpectedMonth, ExpectedYear);
                    if SelectedDate = 0D then
                        UpdateDateText := NoDateSelectedTxt
                    else
                        UpdateDateText := Format(SelectedDate);

                    if not Confirm(ApplyUpdateQst, false, TargetVersion, UpdateDateText, TotalCount) then
                        exit;

                    EnvironmentManagement.SetTargetVersionForEnvironments(SelectedEnvironment, TargetVersion, SelectedDate, ExpectedMonth, ExpectedYear);
                    CurrPage.Update(false);
                end;
            }
            action(GetAllApps)
            {
                Caption = 'Get All Apps';
                Image = RefreshLines;
                ToolTip = 'Refreshes the installed apps of all environments.';
                trigger OnAction()
                var
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    GetAllAppsQst: Label 'Do you want to refresh the installed apps of all environments?';
                begin
                    if not Confirm(GetAllAppsQst, true) then
                        exit;
                    EnvironmentManagement.GetAllInstalledApps(true);
                    CurrPage.Update(false);
                end;
            }
            action(GetSelectedApps)
            {
                Caption = 'Get Selected Apps';
                Image = RefreshLines;
                ToolTip = 'Refreshes the installed apps of the selected environments.';
                trigger OnAction()
                var
                    SelectedEnvironment: Record "D4P BC Environment";
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    SelectedCount: Integer;
                    NoEnvironmentsSelectedErr: Label 'Select at least one environment.';
                    GetSelectedAppsQst: Label 'Refresh the installed apps of %1 selected environment(s)?', Comment = '%1 = Number of selected environments';
                begin
                    CurrPage.SetSelectionFilter(SelectedEnvironment);
                    SelectedCount := SelectedEnvironment.Count();
                    if SelectedCount = 0 then
                        Error(NoEnvironmentsSelectedErr);

                    if not Confirm(GetSelectedAppsQst, true, SelectedCount) then
                        exit;

                    EnvironmentManagement.GetInstalledAppsForEnvironments(SelectedEnvironment, true);
                    CurrPage.Update(false);
                end;
            }
            action(CreateNewEnvironment)
            {
                Caption = 'New';
                Image = NewProperties;
                ToolTip = 'Creates a new environment.';
                trigger OnAction()
                var
                    BCTenant: Record "D4P BC Tenant";
                    NewEnvironmentDialog: Page "D4P New Environment Dialog";
                begin
                    BCTenant.Get(Rec."Customer No.", Rec."Tenant ID");
                    NewEnvironmentDialog.SetBCTenant(BCTenant);
                    if NewEnvironmentDialog.RunModal() = Action::OK then
                        NewEnvironmentDialog.CreateNewBCEnvironment();
                end;
            }
            action(CopyEnvironment)
            {
                Caption = 'Copy Selected Environments';
                Image = Copy;
                ToolTip = 'Creates a copy for each selected environment using the same new name and type.';
                trigger OnAction()
                var
                    SelectedEnvironment: Record "D4P BC Environment";
                    FirstSelectedEnvironment: Record "D4P BC Environment";
                    BCTenant: Record "D4P BC Tenant";
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    CopyEnvironmentDialog: Page "D4P Copy Environment Dialog";
                    TenantKeys: Dictionary of [Text, Boolean];
                    TenantKey: Text;
                    NewEnvironmentName: Text[100];
                    NewEnvironmentType: Enum "D4P Environment Type";
                    SelectedCount: Integer;
                    NoEnvironmentsSelectedErr: Label 'Select at least one environment.';
                    SameTenantSelectionErr: Label 'Select no more than one environment per tenant when using a shared destination name.';
                    CopiesScheduledMsg: Label 'Copy requests for %1 environment(s) to %2 successfully scheduled.', Comment = '%1 = Number of environments, %2 = New Environment Name';
                begin
                    CurrPage.SetSelectionFilter(SelectedEnvironment);
                    SelectedCount := SelectedEnvironment.Count();
                    if SelectedCount = 0 then
                        Error(NoEnvironmentsSelectedErr);

                    if not SelectedEnvironment.FindSet() then
                        exit;

                    FirstSelectedEnvironment := SelectedEnvironment;
                    repeat
                        TenantKey := StrSubstNo('%1|%2', SelectedEnvironment."Customer No.", SelectedEnvironment."Tenant ID");
                        if TenantKeys.ContainsKey(TenantKey) then
                            Error(SameTenantSelectionErr);
                        TenantKeys.Add(TenantKey, true);
                    until SelectedEnvironment.Next() = 0;

                    CopyEnvironmentDialog.SetCurrentBCEnvironment(FirstSelectedEnvironment.Name);
                    if CopyEnvironmentDialog.RunModal() <> Action::OK then
                        exit;

                    CopyEnvironmentDialog.GetCopyDetails(NewEnvironmentName, NewEnvironmentType);
                    if SelectedEnvironment.FindSet() then
                        repeat
                            BCTenant.Get(SelectedEnvironment."Customer No.", SelectedEnvironment."Tenant ID");
                            EnvironmentManagement.CopyBCEnvironment(
                                BCTenant, SelectedEnvironment.Name, NewEnvironmentName, NewEnvironmentType, false);
                        until SelectedEnvironment.Next() = 0;

                    Message(CopiesScheduledMsg, SelectedCount, NewEnvironmentName);
                end;
            }
            action(InstallAppSourceApp)
            {
                Caption = 'Install AppSource App';
                Image = NewItem;
                ToolTip = 'Install an AppSource app on all selected environments.';
                trigger OnAction()
                var
                    SelectedEnvironment: Record "D4P BC Environment";
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    InstallAppDialog: Page "D4P Install App Dialog";
                    AppId: Guid;
                    InstallDependencies: Boolean;
                    UseEnvironmentUpdateWindow: Boolean;
                    LanguageId: Text;
                    TargetVersion: Text;
                    NoEnvironmentsSelectedErr: Label 'Select at least one environment.';
                begin
                    CurrPage.SetSelectionFilter(SelectedEnvironment);
                    if SelectedEnvironment.IsEmpty() then
                        Error(NoEnvironmentsSelectedErr);

                    InstallAppDialog.SetSelectedEnvironmentCount(SelectedEnvironment.Count());
                    if InstallAppDialog.RunModal() <> Action::OK then
                        exit;

                    InstallAppDialog.GetInstallOptions(AppId, TargetVersion, LanguageId, UseEnvironmentUpdateWindow, InstallDependencies);
                    EnvironmentManagement.InstallAppSourceAppOnEnvironments(
                        SelectedEnvironment, AppId, TargetVersion, LanguageId, UseEnvironmentUpdateWindow, InstallDependencies);
                end;
            }
            action(RenameEnvironment)
            {
                Caption = 'Rename';
                Image = NewStatusChange;
                ToolTip = 'Renames selected environment.';
                trigger OnAction()
                var
                    BCTenant: Record "D4P BC Tenant";
                    RenameEnvironmentDialog: Page "D4P Rename Environment Dialog";
                begin
                    BCTenant.Get(Rec."Customer No.", Rec."Tenant ID");
                    RenameEnvironmentDialog.SetBCTenant(BCTenant);
                    RenameEnvironmentDialog.SetCurrentBCEnvironment(Rec.Name);
                    if RenameEnvironmentDialog.RunModal() = Action::OK then
                        RenameEnvironmentDialog.RenameEnvironment();
                end;
            }
            action(DeleteAllFetched)
            {
                Caption = 'Delete Selected';
                Image = Delete;
                ToolTip = 'Delete selected non-production environments from Business Central and remove their local data. Production environments are skipped.';
                trigger OnAction()
                var
                    Environment: Record "D4P BC Environment";
                    BCTenant: Record "D4P BC Tenant";
                    EnvironmentHelper: Codeunit "D4P BC Environment Helper";
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    ProgressDialog: Dialog;
                    DeletedCount: Integer;
                    FailedCount: Integer;
                    ProcessedCount: Integer;
                    RecordCount: Integer;
                    SelectedCount: Integer;
                    ErrorMessage: Text;
                    FailureDetails: TextBuilder;
                    FailureLineTxt: Label '\%1: %2', Comment = '%1 = Environment Name, %2 = Error message';
                    DeleteQst: Label 'Are you sure you want to delete %1 selected environment(s) from Business Central and all related local data?', Comment = '%1 = Number of selected records';
                    DeleteSkipProductionQst: Label '%1 Production environment(s) will be skipped.\\Are you sure you want to delete the other %2 selected environment(s) from Business Central and all related local data?', Comment = '%1 = Number of skipped Production records, %2 = Number of records to delete';
                    OnlyProductionSelectedErr: Label 'Production environments cannot be deleted with this action. Select at least one non-production environment.';
                    ProcessingMsg: Label 'Deleting environment #1#### of #2#### @3@@@@@@@@@@@@@@@@@@@@@@@@\Environment: #4####################', Comment = '%1 = Processed count, %2 = Total environments, %3 = Progress bar, %4 = Environment name';
                    EnvironmentsDeletedMsg: Label '%1 environment(s) marked for deletion in Business Central and removed from local data.', Comment = '%1 = Number of deleted environments';
                    CompletedWithErrorsMsg: Label '%1 of %2 environment(s) marked for deletion. %3 failed.%4', Comment = '%1 = Deleted count, %2 = Total count, %3 = Failed count, %4 = Failure details';
                begin
                    CurrPage.SetSelectionFilter(Environment);
                    SelectedCount := Environment.Count();
                    if SelectedCount = 0 then
                        exit;

                    Environment.SetFilter(Type, '<>%1', 'Production');
                    RecordCount := Environment.Count();
                    if RecordCount = 0 then
                        Error(OnlyProductionSelectedErr);

                    if RecordCount < SelectedCount then begin
                        if not Confirm(DeleteSkipProductionQst, false, SelectedCount - RecordCount, RecordCount) then
                            exit;
                    end else
                        if not Confirm(DeleteQst, false, RecordCount) then
                            exit;

                    if GuiAllowed then begin
                        ProgressDialog.Open(ProcessingMsg);
                        ProgressDialog.Update(2, RecordCount);
                    end;

                    if Environment.FindSet() then begin
                        repeat
                            ProcessedCount += 1;
                            if GuiAllowed then begin
                                ProgressDialog.Update(1, ProcessedCount);
                                ProgressDialog.Update(3, Round(ProcessedCount / RecordCount * 10000, 1));
                                ProgressDialog.Update(4, Environment.Name);
                            end;

                            BCTenant.Get(Environment."Customer No.", Environment."Tenant ID");
                            if EnvironmentManagement.TryDeleteBCEnvironment(BCTenant, Environment.Name, ErrorMessage) then begin
                                EnvironmentHelper.DeleteLocalEnvironmentData(Environment);
                                DeletedCount += 1;
                                Commit();
                            end else begin
                                FailedCount += 1;
                                FailureDetails.Append(StrSubstNo(FailureLineTxt, Environment.Name, ErrorMessage));
                            end;
                        until Environment.Next() = 0;
                    end;

                    if GuiAllowed then
                        ProgressDialog.Close();

                    CurrPage.Update(false);
                    if FailedCount > 0 then
                        Message(CompletedWithErrorsMsg, DeletedCount, RecordCount, FailedCount, FailureDetails.ToText())
                    else
                        Message(EnvironmentsDeletedMsg, DeletedCount);
                end;
            }
        }
        area(Navigation)
        {
            action(EnvironmentDetails)
            {
                Caption = 'Details';
                Image = ViewDetails;
                RunObject = page "D4P BC Environment Card";
                RunPageLink = "Customer No." = field("Customer No."),
                            "Tenant ID" = field("Tenant ID"),
                            Name = field(Name);
                ToolTip = 'View detailed information about this environment.';
            }
            action(InstalledApps)
            {
                Caption = 'Installed Apps';
                Image = ExternalDocument;
                RunObject = page "D4P BC Installed Apps List";
                RunPageLink = "Customer No." = field("Customer No."),
                            "Tenant ID" = field("Tenant ID"),
                            "Environment Name" = field(Name);
                ToolTip = 'View apps installed in this environment.';
            }
            action(RunTelemetryQuery)
            {
                Caption = 'Run Query';
                Image = Start;
                ToolTip = 'Select and run a telemetry query directly using the selected environment''s configuration.';

                trigger OnAction()
                var
                    TelemetryHelper: Codeunit "D4P Telemetry Helper";
                begin
                    TelemetryHelper.RunTelemetryQuery(Rec);
                end;
            }
            action(KQLQueries)
            {
                Caption = 'KQL Queries';
                Image = Log;
                ToolTip = 'View and execute KQL queries for telemetry data analysis on the selected environment.';

                trigger OnAction()
                var
                    TelemetryHelper: Codeunit "D4P Telemetry Helper";
                begin
                    TelemetryHelper.OpenKQLQueriesPage(Rec);
                end;
            }
            action(SetAppInsightsConnectionString)
            {
                Caption = 'Set Application Insights Connection String';
                Image = Setup;
                ToolTip = 'Sets the Application Insights connection string for the selected environment (telemetry).';
                trigger OnAction()
                var
                    BCTenant: Record "D4P BC Tenant";
                    EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
                    AppInsightsMsg: Label 'Are you sure you want to set the Application Insights connection string for environment %1?\Please be aware that this will RESTART the environment.', Comment = '%1 = Environment Name';
                    RemoveAppInsightsMsg: Label 'Are you sure you want to remove the Application Insights connection string for environment %1?\Please be aware that this will RESTART the environment.', Comment = '%1 = Environment Name';
                begin
                    BCTenant.Get(Rec."Customer No.", Rec."Tenant ID");
                    if Rec."Application Insights String" <> '' then begin
                        if Confirm(AppInsightsMsg, false, Rec.Name) then
                            EnvironmentManagement.SetApplicationInsightsConnectionString(Rec);
                    end else
                        if Confirm(RemoveAppInsightsMsg, false, Rec.Name) then
                            EnvironmentManagement.SetApplicationInsightsConnectionString(Rec);
                end;
            }
            action(Features)
            {
                Caption = 'Features';
                Image = Setup;
                RunObject = page "D4P BC Environment Features";
                RunPageLink = "Customer No." = field("Customer No."),
                            "Tenant ID" = field("Tenant ID"),
                            "Environment Name" = field(Name);
                ToolTip = 'View and manage features for this environment.';
            }
            action(Backups)
            {
                Caption = 'Backups';
                Enabled = Rec.Type = 'Production';
                Image = History;
                RunObject = page "D4P BC Environment Backups";
                RunPageLink = "Customer No." = field("Customer No."),
                            "Tenant ID" = field("Tenant ID"),
                            "Environment Name" = field(Name);
                ToolTip = 'View and manage backups for this environment.';
            }
            action(Capacity)
            {
                Caption = 'Capacity';
                Image = Capacity;
                ToolTip = 'View capacity information for all environments.';

                trigger OnAction()
                var
                    CapacityHeader: Record "D4P BC Capacity Header";
                    CapacityWorksheet: Page "D4P BC Capacity Worksheet";
                begin
                    CapacityHeader.SetRange("Customer No.", Rec."Customer No.");
                    CapacityHeader.SetRange("Tenant ID", Rec."Tenant ID");
                    CapacityWorksheet.SetTableView(CapacityHeader);
                    CapacityWorksheet.Run();
                end;
            }
            action(Sessions)
            {
                Caption = 'Sessions';
                Image = Users;
                ToolTip = 'View active sessions for this environment.';

                trigger OnAction()
                var
                    SessionsPage: Page "D4P BC Environment Sessions";
                begin
                    SessionsPage.SetEnvironmentContext(Rec);
                    SessionsPage.Run();
                end;
            }
            action(Operations)
            {
                Caption = 'Operations';
                Image = ServiceTasks;
                ToolTip = 'View operations history for this environment.';

                trigger OnAction()
                var
                    OperationsPage: Page "D4P BC Environment Operations";
                begin
                    OperationsPage.SetEnvironmentContext(Rec);
                    OperationsPage.Run();
                end;
            }
        }
        area(Promoted)
        {
            group(EnvironmentTasks)
            {
                Caption = 'Environment Tasks';
                actionref(GetEnvironmentsPromoted; GetEnvironments)
                {
                }
                actionref(GetAllEnvironmentsPromoted; GetAllEnvironments)
                {
                }
                actionref(EnvironmentDetailsPromoted; EnvironmentDetails)
                {
                }
                actionref(GetEnvironmentUpdateInfoPromoted; GetEnvironmentUpdateInfo)
                {
                }
                actionref(GetSelectedUpdatesPromoted; GetSelectedUpdates)
                {
                }
                actionref(RescheduleUpdatesPromoted; RescheduleUpdates)
                {
                }
                actionref(CopyEnvironmentPromoted; CopyEnvironment)
                {
                }
            }
            group(AppsTasks)
            {
                Caption = 'App Tasks';
                actionref(InstalledAppsPromoted; InstalledApps)
                {
                }
                actionref(GetAllAppsPromoted; GetAllApps)
                {
                }
                actionref(GetSelectedAppsPromoted; GetSelectedApps)
                {
                }
                actionref(InstallAppSourceAppPromoted; InstallAppSourceApp)
                {
                }
            }
            group(TelemetryTasks)
            {
                Caption = 'Telemetry';
                actionref(RunTelemetryQueryPromoted; RunTelemetryQuery)
                {
                }
                actionref(KQLQueriesPromoted; KQLQueries)
                {
                }
                actionref(SetAppInsightsConnectionStringPromoted; SetAppInsightsConnectionString)
                {
                }
            }
            group(AdvancedTasks)
            {
                Caption = 'Advanced';
                actionref(FeaturesPromoted; Features)
                {
                }
                actionref(CapacityPromoted; Capacity)
                {
                }
                actionref(SessionsPromoted; Sessions)
                {
                }
                actionref(OperationsPromoted; Operations)
                {
                }
                actionref(CreateNewEnvironmentPromoted; CreateNewEnvironment)
                {
                }
                actionref(RenameEnvironmentPromoted; RenameEnvironment)
                {
                }
                actionref(DeleteAllFetchedPromoted; DeleteAllFetched)
                {
                }
            }
        }
    }

    views
    {

        view(ActiveEnvironments)
        {
            Caption = 'Active Environments';
            Filters = where(State = const('Active'));
        }
        view(ActiveProductionEnvironments)
        {
            Caption = 'Active Production Environments';
            Filters = where(Type = const('Production'), State = const('Active'));
        }
        view(ActiveWithoutTelemetry)
        {
            Caption = 'Active Production without Telemetry';
            Filters = where(Type = const('Production'), State = const('Active'), "Application Insights String" = filter(''));
        }
        view(ActiveSandboxEnvironments)
        {
            Caption = 'Active Sandbox Environments';
            Filters = where(Type = const('Sandbox'), State = const('Active'));
        }
        view(ActiveSandboxWithoutTelemetry)
        {
            Caption = 'Active Sandbox without Telemetry';
            Filters = where(Type = const('Sandbox'), State = const('Active'), "Application Insights String" = filter(''));
        }
    }
    var
        StateStyleExpr: Text;

    trigger OnOpenPage()
    var
        BCEnvironment: Record "D4P BC Environment";
    begin
        BCEnvironment.SetRange("Sorting Customer Name", '');
        if BCEnvironment.FindSet(true) then
            repeat
                BCEnvironment.UpdateSortingCustomerName();
                if BCEnvironment."Sorting Customer Name" <> '' then
                    BCEnvironment.Modify();
            until BCEnvironment.Next() = 0;

        Rec.SetCurrentKey("Sorting Customer Name", Name);
        Rec.Ascending(true);
    end;

    trigger OnAfterGetRecord()
    begin
        // Set style for State field
        if Rec.State <> 'Active' then
            StateStyleExpr := Format(PageStyle::Unfavorable)
        else
            StateStyleExpr := Format(PageStyle::Standard);
    end;

    local procedure RefreshEnvironmentUpdates(var BCEnvironment: Record "D4P BC Environment")
    var
        EnvironmentManagement: Codeunit "D4P BC Environment Mgt";
        ProgressDialog: Dialog;
        ProcessedCount: Integer;
        TotalCount: Integer;
        ConfirmMsg: Label 'This will refresh the current version and update status for %1 environment(s). Continue?', Comment = '%1 = Number of environments';
        NoEnvironmentsToUpdateErr: Label 'No environments to update.';
        ProcessingMsg: Label 'Processing environment #1#### of #2#### @3@@@@@@@@@@@@@@@@@@@@@@@@', Comment = '%1 = index, %2 = total environments, %3 = Progress bar';
        SuccessMsg: Label 'Successfully processed %1 environment(s).', Comment = '%1 = Number of processed environments';
    begin
        TotalCount := BCEnvironment.Count();
        if TotalCount = 0 then
            Error(NoEnvironmentsToUpdateErr);

        if not Confirm(ConfirmMsg, true, TotalCount) then
            exit;

        ProgressDialog.Open(ProcessingMsg);
        ProgressDialog.Update(2, TotalCount);

        BCEnvironment.SetCurrentKey("Customer No.", "Tenant ID", Name);
        BCEnvironment.Ascending(true);
        BCEnvironment.ReadIsolation := IsolationLevel::ReadUncommitted;
        if BCEnvironment.FindSet() then
            repeat
                ProcessedCount += 1;
                ProgressDialog.Update(1, ProcessedCount);
                ProgressDialog.Update(3, Round(ProcessedCount / TotalCount * 10000, 1));
                EnvironmentManagement.RefreshEnvironmentVersionAndUpdates(BCEnvironment);
            until BCEnvironment.Next() = 0;

        ProgressDialog.Close();
        Message(SuccessMsg, ProcessedCount);
        CurrPage.Update(false);
    end;
}
