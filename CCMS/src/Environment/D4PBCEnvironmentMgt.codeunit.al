namespace D4P.CCMS.Environment;

using D4P.CCMS.Connector;
using D4P.CCMS.Extension;
using D4P.CCMS.Setup;
using D4P.CCMS.Tenant;

codeunit 62000 "D4P BC Environment Mgt"
{
    var
        AdminAPIClient: Codeunit D4PBCAdminAPIClient;

    procedure ShowDebugMessagePublic(ResponseText: Text; ActionName: Text)
    begin
        // Kept for backward compatibility - now handled by API Helper
    end;

    procedure GetEnvironments(var BCTenant: Record "D4P BC Tenant")
    var
        ErrorMessage: Text;
    begin
        if not GetEnvironmentsForTenant(BCTenant, ErrorMessage) then
            Error(ErrorMessage);
    end;

    procedure GetEnvironmentsForTenant(var BCTenant: Record "D4P BC Tenant"; var ErrorMessage: Text) Success: Boolean
    var
        BCEnvironment: Record "D4P BC Environment";
        EnvironmentsToFetchApps: List of [Text];
        EnvironmentsToRefreshUpdates: List of [Text];
        ReturnedEnvironmentNames: List of [Text];
        JsonArray: JsonArray;
        JsonObjectLoop: JsonObject;
        JsonResponse: JsonObject;
        JsonToken: JsonToken;
        JsonTokenField: JsonToken;
        JsonTokenLoop: JsonToken;
        EnvironmentName: Text;
        PreviousVersion: Text;
    begin
        ClearLastError();
        if not TryGetEnvironmentResponse(BCTenant, JsonResponse) then begin
            ErrorMessage := GetLastErrorText();
            SetEnvironmentFetchStatus(BCTenant, ErrorMessage);
            exit(false);
        end;

        if JsonResponse.Get('value', JsonToken) then begin
            JsonArray := JsonToken.AsArray();

            // Update existing environments in place so data from other calls (e.g. update information) is kept
            foreach JsonTokenLoop in JsonArray do begin
                JsonObjectLoop := JsonTokenLoop.AsObject();
                if IsSoftDeletedEnvironment(JsonObjectLoop) then
                    continue;

                if JsonObjectLoop.Get('name', JsonTokenField) then begin
                    EnvironmentName := JsonTokenField.AsValue().AsText();
                    ReturnedEnvironmentNames.Add(EnvironmentName);

                    if BCEnvironment.Get(BCTenant."Customer No.", BCTenant."Tenant ID", EnvironmentName) then begin
                        PreviousVersion := BCEnvironment."Current Version";
                        ApplyEnvironmentJson(JsonObjectLoop, BCEnvironment);
                        BCEnvironment.UpdateSortingCustomerName();
                        if BCEnvironment."Current Version" <> PreviousVersion then begin
                            ClearEnvironmentUpdateFields(BCEnvironment);
                            EnvironmentsToRefreshUpdates.Add(BCEnvironment.Name);
                        end;
                        BCEnvironment.Modify();
                    end else begin
                        BCEnvironment.Init();
                        BCEnvironment."Customer No." := BCTenant."Customer No.";
                        BCEnvironment."Tenant ID" := BCTenant."Tenant ID";
                        BCEnvironment.Name := CopyStr(EnvironmentName, 1, MaxStrLen(BCEnvironment.Name));
                        ApplyEnvironmentJson(JsonObjectLoop, BCEnvironment);
                        BCEnvironment.Insert();
                        EnvironmentsToFetchApps.Add(BCEnvironment.Name);
                        EnvironmentsToRefreshUpdates.Add(BCEnvironment.Name);
                    end;
                end;
            end;

            DeleteEnvironmentsNotReturned(BCTenant, ReturnedEnvironmentNames);
            RefreshEnvironmentUpdates(BCTenant, EnvironmentsToRefreshUpdates);

            foreach EnvironmentName in EnvironmentsToFetchApps do begin
                BCEnvironment.Get(BCTenant."Customer No.", BCTenant."Tenant ID", EnvironmentName);
                if not GetInstalledAppsForEnvironment(BCEnvironment, ErrorMessage) then begin
                    SetEnvironmentFetchStatus(BCTenant, ErrorMessage);
                    exit(false);
                end;
            end;
        end;

        SetEnvironmentFetchStatus(BCTenant, '');
        Success := true;
    end;

    local procedure IsSoftDeletedEnvironment(EnvironmentJson: JsonObject): Boolean
    var
        JsonTokenField: JsonToken;
        JsonValue: JsonValue;
    begin
        if EnvironmentJson.Get('status', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            if LowerCase(JsonValue.AsText()) = 'softdeleted' then
                exit(true);
        end;

        if EnvironmentJson.Get('SoftDeletedOn', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            if not JsonValue.IsNull() and (JsonValue.AsText() <> '') then
                exit(true);
        end;

        exit(false);
    end;

    local procedure ApplyEnvironmentJson(EnvironmentJson: JsonObject; var BCEnvironment: Record "D4P BC Environment")
    var
        JsonVersionDetails: JsonObject;
        JsonTokenField: JsonToken;
        JsonValue: JsonValue;
    begin
        ClearEnvironmentApiFields(BCEnvironment);

        if EnvironmentJson.Get('applicationFamily', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Application Family" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('type', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment.Type := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('status', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment.State := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('countryCode', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Country/Region" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('applicationVersion', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Current Version" := JsonValue.AsText();
            BCEnvironment.UpdateEnvironmentVersion();
        end;
        if EnvironmentJson.Get('friendlyName', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Friendly Name" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('aadTenantId', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            if not Evaluate(BCEnvironment."AAD Tenant ID", JsonValue.AsText()) then
                BCEnvironment."AAD Tenant ID" := CreateGuid(); // Fallback if evaluation fails
        end;
        if EnvironmentJson.Get('webClientLoginUrl', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Web Client Login URL" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('webServiceUrl', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Web Service URL" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('locationName', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Location Name" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('geoName', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Geo Name" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('ringName', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Ring Name" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('appInsightsKey', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Application Insights String" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('SoftDeletedOn', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            if not Evaluate(BCEnvironment."Soft Deleted On", JsonValue.AsText()) then
                BCEnvironment."Soft Deleted On" := 0DT; // Clear if evaluation fails
        end;
        if EnvironmentJson.Get('HardDeletePendingOn', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            if not Evaluate(BCEnvironment."Hard Delete Pending On", JsonValue.AsText()) then
                BCEnvironment."Hard Delete Pending On" := 0DT; // Clear if evaluation fails
        end;
        if EnvironmentJson.Get('DeleteReason', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Delete Reason" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('appSourceAppsUpdateCadence', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."AppSource Apps Update Cadence" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('platformVersion', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Platform Version" := JsonValue.AsText();
        end;
        if EnvironmentJson.Get('linkedPowerPlatformEnvironmentId', JsonTokenField) then begin
            JsonValue := JsonTokenField.AsValue();
            BCEnvironment."Linked PowerPlatform Env ID" := JsonValue.AsText();
        end;
        // Handle nested versionDetails object
        if EnvironmentJson.Get('versionDetails', JsonTokenField) then
            if JsonTokenField.IsObject() then begin
                JsonVersionDetails := JsonTokenField.AsObject();
                if JsonVersionDetails.Get('gracePeriodStartDate', JsonTokenField) then begin
                    JsonValue := JsonTokenField.AsValue();
                    if not Evaluate(BCEnvironment."Grace Period Start Date", JsonValue.AsText()) then
                        BCEnvironment."Grace Period Start Date" := 0DT; // Clear if evaluation fails
                end;
                if JsonVersionDetails.Get('enforcedUpdatePeriodStartDate', JsonTokenField) then begin
                    JsonValue := JsonTokenField.AsValue();
                    if not Evaluate(BCEnvironment."Enforced Update Period Start", JsonValue.AsText()) then
                        BCEnvironment."Enforced Update Period Start" := 0DT; // Clear if evaluation fails
                end;
            end;
    end;

    // Clears the fields filled from the environments endpoint so values the API no longer returns don't linger
    local procedure ClearEnvironmentApiFields(var BCEnvironment: Record "D4P BC Environment")
    begin
        Clear(BCEnvironment."Application Family");
        Clear(BCEnvironment.Type);
        Clear(BCEnvironment.State);
        Clear(BCEnvironment."Country/Region");
        Clear(BCEnvironment."Current Version");
        Clear(BCEnvironment."Environment Version");
        Clear(BCEnvironment."Friendly Name");
        Clear(BCEnvironment."AAD Tenant ID");
        Clear(BCEnvironment."Web Client Login URL");
        Clear(BCEnvironment."Web Service URL");
        Clear(BCEnvironment."Location Name");
        Clear(BCEnvironment."Geo Name");
        Clear(BCEnvironment."Ring Name");
        Clear(BCEnvironment."Application Insights String");
        Clear(BCEnvironment."Soft Deleted On");
        Clear(BCEnvironment."Hard Delete Pending On");
        Clear(BCEnvironment."Delete Reason");
        Clear(BCEnvironment."AppSource Apps Update Cadence");
        Clear(BCEnvironment."Platform Version");
        Clear(BCEnvironment."Linked PowerPlatform Env ID");
        Clear(BCEnvironment."Grace Period Start Date");
        Clear(BCEnvironment."Enforced Update Period Start");
    end;

    local procedure ClearEnvironmentUpdateFields(var BCEnvironment: Record "D4P BC Environment")
    begin
        Clear(BCEnvironment."Target Version");
        Clear(BCEnvironment."Selected DateTime");
        Clear(BCEnvironment."Latest Selectable Date");
        Clear(BCEnvironment."Ignore Update Window");
        Clear(BCEnvironment."Rollout Status");
        Clear(BCEnvironment."Target Version Type");
        Clear(BCEnvironment."Expected Availability");
        Clear(BCEnvironment.Available);
    end;

    local procedure DeleteEnvironmentsNotReturned(BCTenant: Record "D4P BC Tenant"; ReturnedEnvironmentNames: List of [Text])
    var
        BCEnvironment: Record "D4P BC Environment";
    begin
        BCEnvironment.SetRange("Customer No.", BCTenant."Customer No.");
        BCEnvironment.SetRange("Tenant ID", BCTenant."Tenant ID");
        if BCEnvironment.FindSet(true) then
            repeat
                if not ReturnedEnvironmentNames.Contains(BCEnvironment.Name) then
                    BCEnvironment.Delete();
            until BCEnvironment.Next() = 0;
    end;

    local procedure RefreshEnvironmentUpdates(BCTenant: Record "D4P BC Tenant"; EnvironmentNames: List of [Text])
    var
        BCEnvironment: Record "D4P BC Environment";
        EnvironmentName: Text;
    begin
        foreach EnvironmentName in EnvironmentNames do
            if BCEnvironment.Get(BCTenant."Customer No.", BCTenant."Tenant ID", EnvironmentName) then
                if BCEnvironment.State = 'Active' then
                    GetEnvironmentUpdates(BCEnvironment, false);
    end;

    local procedure SetEnvironmentFetchStatus(var BCTenant: Record "D4P BC Tenant"; ErrorMessage: Text)
    begin
        BCTenant."Env. Fetch Failed" := ErrorMessage <> '';
        BCTenant."Env. Fetch Error" := CopyStr(ErrorMessage, 1, MaxStrLen(BCTenant."Env. Fetch Error"));
        BCTenant."Last Env. Fetch" := CurrentDateTime();
        BCTenant.Modify();
    end;

    [TryFunction]
    local procedure TryGetEnvironmentResponse(var BCTenant: Record "D4P BC Tenant"; var JsonResponse: JsonObject)
    var
        FailedToFetchErr: Label 'Failed to fetch data from Endpoint: %1', Comment = '%1 = Error message';
    begin
        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Get('/applications/businesscentral/environments', JsonResponse) then
            Error(FailedToFetchErr, Format(JsonResponse));
    end;

    procedure GetAllInstalledApps(ShowProgressDialog: Boolean)
    var
        BCEnvironment: Record "D4P BC Environment";
    begin
        GetInstalledAppsForEnvironments(BCEnvironment, ShowProgressDialog);
    end;

    procedure GetInstalledAppsForEnvironments(var BCEnvironment: Record "D4P BC Environment"; ShowProgressDialog: Boolean)
    var
        ProgressDialog: Dialog;
        TotalCount, ProcessedCount, FailedCount : Integer;
        ErrorMessage: Text;
        FailureDetails: TextBuilder;
        ProcessingMsg: Label 'Processing environment #1#### of #2#### @3@@@@@@@@@@@@@@@@@@@@@@@@', Comment = '%1 - Processed count, %2 - Total count, %3 - Percentage complete';
        SuccessMsg: Label 'Installed apps retrieved for %1 environment(s).', Comment = '%1 = Number of environments';
        CompletedWithErrorsMsg: Label 'Installed apps retrieved for %1 of %2 environment(s). %3 failed:%4', Comment = '%1 = Successful count, %2 = Total count, %3 = Failed count, %4 = Error details';
        FailureLineTxt: Label '\%1 - %2: %3', Comment = '%1 = Customer No., %2 = Environment Name, %3 = Error message';
    begin
        if not BCEnvironment.FindSet() then
            exit;

        TotalCount := BCEnvironment.Count();
        if ShowProgressDialog and GuiAllowed then begin
            ProgressDialog.Open(ProcessingMsg);
            ProgressDialog.Update(2, TotalCount);
        end;
        repeat
            ProcessedCount += 1;
            if ShowProgressDialog and GuiAllowed then begin
                ProgressDialog.Update(1, ProcessedCount);
                ProgressDialog.Update(3, Round(ProcessedCount / TotalCount * 10000, 1));
            end;
            if not GetInstalledAppsForEnvironment(BCEnvironment, ErrorMessage) then begin
                FailedCount += 1;
                FailureDetails.Append(StrSubstNo(FailureLineTxt, BCEnvironment."Customer No.", BCEnvironment.Name, ErrorMessage));
            end;
            Commit(); // Keep each environment's apps even if a later environment fails
        until BCEnvironment.Next() = 0;

        if not (ShowProgressDialog and GuiAllowed) then
            exit;

        ProgressDialog.Close();
        if FailedCount > 0 then
            Message(CompletedWithErrorsMsg, TotalCount - FailedCount, TotalCount, FailedCount, FailureDetails.ToText())
        else
            Message(SuccessMsg, TotalCount);
    end;

    procedure GetInstalledApps(var BCEnvironment: Record "D4P BC Environment")
    var
        ErrorMessage: Text;
    begin
        if not GetInstalledAppsForEnvironment(BCEnvironment, ErrorMessage) then
            Error(ErrorMessage);
    end;

    /// <summary>
    /// Replaces the stored installed apps of an environment with the apps returned by the Admin API.
    /// Returns false with the error in ErrorMessage when the API call fails; stored apps are kept in that case.
    /// </summary>
    procedure GetInstalledAppsForEnvironment(var BCEnvironment: Record "D4P BC Environment"; var ErrorMessage: Text): Boolean
    var
        InstalledApp: Record "D4P BC Installed App";
        BCTenant: Record "D4P BC Tenant";
        JsonArray: JsonArray;
        JsonObjectLoop: JsonObject;
        JsonResponse: JsonObject;
        JsonToken: JsonToken;
        JsonTokenLoop: JsonToken;
        JsonValue: JsonValue;
        TenantNotFoundErr: Label 'Tenant %1 was not found for customer %2.', Comment = '%1 = Tenant ID, %2 = Customer No.';
    begin
        ErrorMessage := '';
        if not BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID") then begin
            ErrorMessage := StrSubstNo(TenantNotFoundErr, BCEnvironment."Tenant ID", BCEnvironment."Customer No.");
            exit(false);
        end;

        ClearLastError();
        if not TryGetInstalledAppsResponse(BCTenant, BCEnvironment.Name, JsonResponse) then begin
            ErrorMessage := GetLastErrorText();
            exit(false);
        end;

        InstalledApp.SetRange("Customer No.", BCTenant."Customer No.");
        InstalledApp.SetRange("Tenant ID", BCTenant."Tenant ID");
        InstalledApp.SetRange("Environment Name", BCEnvironment.Name);
        InstalledApp.DeleteAll();

        if JsonResponse.Get('value', JsonToken) then begin
            JsonArray := JsonToken.AsArray();

            InstalledApp.Init();
            InstalledApp."Customer No." := BCTenant."Customer No.";
            InstalledApp."Tenant ID" := BCTenant."Tenant ID";
            InstalledApp."Environment Name" := BCEnvironment.Name;
            InstalledApp."Environment Type" := BCEnvironment.Type;

            foreach JsonTokenLoop in JsonArray do begin
                JsonObjectLoop := JsonTokenLoop.AsObject();
                if JsonObjectLoop.Get('id', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    InstalledApp."App ID" := JsonValue.AsText();
                end;
                if JsonObjectLoop.Get('name', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    InstalledApp."App Name" := JsonValue.AsText();
                end;
                if JsonObjectLoop.Get('publisher', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    InstalledApp."App Publisher" := JsonValue.AsText();
                end;
                if JsonObjectLoop.Get('version', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    InstalledApp."App Version" := JsonValue.AsText();
                end;
                if JsonObjectLoop.Get('state', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    case JsonValue.AsText() of
                        'Installed':
                            InstalledApp.State := Enum::"D4P App State"::Installed;
                        'UpdatePending':
                            InstalledApp.State := Enum::"D4P App State"::"Update Pending";
                        'Updating':
                            InstalledApp.State := Enum::"D4P App State"::Updating;
                        else
                            InstalledApp.State := Enum::"D4P App State"::Installed;
                    end;
                end;
                if JsonObjectLoop.Get('appType', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    case LowerCase(JsonValue.AsText()) of
                        'global':
                            InstalledApp."App Type" := Enum::"D4P App Type"::Global;
                        'pte', 'tenant':
                            InstalledApp."App Type" := Enum::"D4P App Type"::PTE;
                        'dev':
                            InstalledApp."App Type" := Enum::"D4P App Type"::DEV;
                        else
                            InstalledApp."App Type" := Enum::"D4P App Type"::" ";
                    end;
                end;
                if JsonObjectLoop.Get('lastOperationId', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    InstalledApp."Last Operation Id" := JsonValue.AsText();
                end;
                if JsonObjectLoop.Get('lastUpdateAttemptResult', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    case JsonValue.AsText() of
                        'Succeeded':
                            InstalledApp."Last Update Attempt Result" := Enum::"D4P Update Attempt Result"::Succeeded;
                        'Failed':
                            InstalledApp."Last Update Attempt Result" := Enum::"D4P Update Attempt Result"::Failed;
                        'Canceled':
                            InstalledApp."Last Update Attempt Result" := Enum::"D4P Update Attempt Result"::Canceled;
                        'Skipped':
                            InstalledApp."Last Update Attempt Result" := Enum::"D4P Update Attempt Result"::Skipped;
                        else
                            InstalledApp."Last Update Attempt Result" := Enum::"D4P Update Attempt Result"::Succeeded;
                    end;
                end;
                InstalledApp."Available Update Version" := '';
                InstalledApp.Insert();
            end;
        end;
        exit(true);
    end;

    [TryFunction]
    local procedure TryGetInstalledAppsResponse(BCTenant: Record "D4P BC Tenant"; EnvironmentName: Text; var JsonResponse: JsonObject)
    var
        FailedToFetchErr: Label 'Failed to fetch data from Endpoint: %1', Comment = '%1 = Error message';
    begin
        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Get('/applications/businesscentral/environments/' + EnvironmentName + '/apps', JsonResponse) then
            Error(FailedToFetchErr, Format(JsonResponse));
    end;

    procedure RefreshEnvironmentVersionAndUpdates(var BCEnvironment: Record "D4P BC Environment")
    begin
        GetEnvironmentUpdates(BCEnvironment, false, true);
    end;

    procedure GetEnvironmentUpdates(var BCEnvironment: Record "D4P BC Environment"; ShowMessage: Boolean)
    begin
        GetEnvironmentUpdates(BCEnvironment, ShowMessage, false);
    end;

    local procedure GetEnvironmentUpdates(var BCEnvironment: Record "D4P BC Environment"; ShowMessage: Boolean; RecheckVersion: Boolean)
    var
        BCTenant: Record "D4P BC Tenant";
        available: Boolean;
        ignoreUpdateWindow: Boolean;
        selected: Boolean;
        latestSelectableDate: DateTime;
        selectedDateTime: DateTime;
        month: Integer;
        year: Integer;
        JsonArray: JsonArray;
        JsonExpectedAvailability: JsonObject;
        JsonObjectLoop: JsonObject;
        JsonResponse: JsonObject;
        JsonScheduleDetails: JsonObject;
        JsonToken: JsonToken;
        JsonTokenLoop: JsonToken;
        JsonValue: JsonValue;
        FailedToFetchErr: Label 'Failed to fetch environment updates: %1', Comment = '%1 = Error message';
        UpdateStatusErr: Label 'Could not refresh update status for environment %1: %2', Comment = '%1 = Environment name, %2 = API error';
        MissingUpdateStatusErr: Label 'The Admin Center API did not return update status for environment %1.', Comment = '%1 = Environment name';
        NoAvailableUpdatesMsg: Label 'No available updates found for the selected environment.';
        NoSelectedUpdateMsg: Label 'No selected update found for the selected environment.';
        SelectedUpdateVersionFetchedMsg: Label 'Selected update version %1 has been fetched successfully.', Comment = '%1 = Version number';
        Endpoint: Text;
        expectedAvailability: Text;
        rolloutStatus: Text;
        targetVersion: Text;
        targetVersionType: Text;
    begin
        BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID");

        AdminAPIClient.SetTenant(BCTenant);
        Endpoint := '/applications/' + BCEnvironment."Application Family" + '/environments/' + BCEnvironment.Name;
        if RecheckVersion then
            RefreshCurrentVersion(BCEnvironment, Endpoint);

        if AdminAPIClient.Get(Endpoint + '/updates', JsonResponse) then begin
            if JsonResponse.Get('value', JsonToken) then begin
                JsonArray := JsonToken.AsArray();
                targetVersion := '';

                foreach JsonTokenLoop in JsonArray do begin
                    JsonObjectLoop := JsonTokenLoop.AsObject();

                    // Check if this version is selected
                    selected := false;
                    if JsonObjectLoop.Get('selected', JsonTokenLoop) then begin
                        JsonValue := JsonTokenLoop.AsValue();
                        selected := JsonValue.AsBoolean();
                    end;

                    if selected then begin
                        // Get the target version
                        if JsonObjectLoop.Get('targetVersion', JsonTokenLoop) then begin
                            JsonValue := JsonTokenLoop.AsValue();
                            targetVersion := JsonValue.AsText();
                        end;

                        // Get availability status
                        available := false;
                        if JsonObjectLoop.Get('available', JsonTokenLoop) then begin
                            JsonValue := JsonTokenLoop.AsValue();
                            available := JsonValue.AsBoolean();
                        end;

                        // Get target version type
                        targetVersionType := '';
                        if JsonObjectLoop.Get('targetVersionType', JsonTokenLoop) then begin
                            JsonValue := JsonTokenLoop.AsValue();
                            targetVersionType := JsonValue.AsText();
                        end;

                        // Get schedule details if available (for released versions)
                        if JsonObjectLoop.Get('scheduleDetails', JsonTokenLoop) then begin
                            JsonScheduleDetails := JsonTokenLoop.AsObject();

                            // Get selected date time
                            if JsonScheduleDetails.Get('selectedDateTime', JsonTokenLoop) then begin
                                JsonValue := JsonTokenLoop.AsValue();
                                if not JsonValue.IsNull() then
                                    selectedDateTime := JsonValue.AsDateTime();
                            end;

                            // Get latest selectable date
                            if JsonScheduleDetails.Get('latestSelectableDate', JsonTokenLoop) then begin
                                JsonValue := JsonTokenLoop.AsValue();
                                if not JsonValue.IsNull() then
                                    latestSelectableDate := JsonValue.AsDateTime();
                            end;

                            // Get ignore update window
                            ignoreUpdateWindow := false;
                            if JsonScheduleDetails.Get('ignoreUpdateWindow', JsonTokenLoop) then begin
                                JsonValue := JsonTokenLoop.AsValue();
                                ignoreUpdateWindow := JsonValue.AsBoolean();
                            end;

                            // Get rollout status
                            rolloutStatus := '';
                            if JsonScheduleDetails.Get('rolloutStatus', JsonTokenLoop) then begin
                                JsonValue := JsonTokenLoop.AsValue();
                                rolloutStatus := JsonValue.AsText();
                            end;
                        end;

                        // Get expected availability if available (for unreleased versions)
                        expectedAvailability := '';
                        if JsonObjectLoop.Get('expectedAvailability', JsonTokenLoop) then begin
                            JsonExpectedAvailability := JsonTokenLoop.AsObject();

                            if JsonExpectedAvailability.Get('month', JsonTokenLoop) then begin
                                JsonValue := JsonTokenLoop.AsValue();
                                month := JsonValue.AsInteger();
                            end;

                            if JsonExpectedAvailability.Get('year', JsonTokenLoop) then begin
                                JsonValue := JsonTokenLoop.AsValue();
                                year := JsonValue.AsInteger();
                            end;

                            expectedAvailability := Format(year) + '/' + PadStr('', 2 - StrLen(Format(month)), '0') + Format(month);
                        end;
                    end;
                end;

                // Update the environment with the selected update information
                if targetVersion <> '' then begin
                    BCEnvironment."Target Version" := targetVersion;
                    BCEnvironment."Available" := available;
                    BCEnvironment."Target Version Type" := targetVersionType;
                    BCEnvironment."Selected DateTime" := selectedDateTime;
                    BCEnvironment."Latest Selectable Date" := latestSelectableDate;
                    BCEnvironment."Ignore Update Window" := ignoreUpdateWindow;
                    BCEnvironment."Rollout Status" := rolloutStatus;
                    BCEnvironment."Expected Availability" := expectedAvailability;
                    BCEnvironment.Modify();
                    if ShowMessage then
                        Message(SelectedUpdateVersionFetchedMsg, targetVersion);
                end else begin
                    if RecheckVersion then begin
                        ClearEnvironmentUpdateFields(BCEnvironment);
                        BCEnvironment.Modify();
                    end;
                    if ShowMessage then
                        Message(NoSelectedUpdateMsg);
                end;
            end else begin
                if RecheckVersion then
                    Error(MissingUpdateStatusErr, BCEnvironment.Name);
                if ShowMessage then
                    Message(NoAvailableUpdatesMsg);
            end;
        end else begin
            if RecheckVersion then
                Error(UpdateStatusErr, BCEnvironment.Name, Format(JsonResponse));
            if ShowMessage then
                Error(FailedToFetchErr, Format(JsonResponse));
        end;
    end;

    local procedure RefreshCurrentVersion(var BCEnvironment: Record "D4P BC Environment"; Endpoint: Text)
    var
        Environments: JsonArray;
        EnvironmentJson: JsonObject;
        JsonResponse: JsonObject;
        EnvironmentsToken: JsonToken;
        EnvironmentToken: JsonToken;
        VersionDetails: JsonToken;
        VersionToken: JsonToken;
        FailedToFetchVersionErr: Label 'Could not fetch the current version for environment %1: %2', Comment = '%1 = Environment name, %2 = API error';
        MissingVersionErr: Label 'The Admin Center API did not return a current version for environment %1.', Comment = '%1 = Environment name';
        CurrentVersion: Text;
    begin
        if not AdminAPIClient.Get(Endpoint, JsonResponse) then
            Error(FailedToFetchVersionErr, BCEnvironment.Name, Format(JsonResponse));

        EnvironmentJson := JsonResponse;
        if JsonResponse.Get('value', EnvironmentsToken) then begin
            if not EnvironmentsToken.IsArray() then
                Error(MissingVersionErr, BCEnvironment.Name);

            Environments := EnvironmentsToken.AsArray();
            if Environments.Count() <> 1 then
                Error(MissingVersionErr, BCEnvironment.Name);

            Environments.Get(0, EnvironmentToken);
            if not EnvironmentToken.IsObject() then
                Error(MissingVersionErr, BCEnvironment.Name);
            EnvironmentJson := EnvironmentToken.AsObject();
        end;

        if EnvironmentJson.Get('applicationVersion', VersionToken) then
            if VersionToken.IsValue() then
                if not VersionToken.AsValue().IsNull() then
                    CurrentVersion := VersionToken.AsValue().AsText();
        if (CurrentVersion = '') and EnvironmentJson.Get('versionDetails', VersionDetails) then
            if VersionDetails.IsObject() then
                CurrentVersion := VersionDetails.AsObject().GetText('version', true);

        if CurrentVersion = '' then
            Error(MissingVersionErr, BCEnvironment.Name);

        BCEnvironment."Current Version" := CurrentVersion;
        BCEnvironment.UpdateEnvironmentVersion();
    end;

    procedure GetAllAvailableAppUpdates(ShowProgressDialog: Boolean)
    var
        BCEnvironment: Record "D4P BC Environment";
        ProgressDialog: Dialog;
        TotalCount, ProcessedCount : Integer;
        ProcessingMsg: Label 'Processing environment #1#### of #2#### @3@@@@@@@@@@@@@@@@@@@@@@@@', Comment = '%1 - Processed count, %2 - Total count, %3 - Percentage complete';
    begin
        BCEnvironment.SetRange("State", 'Active');
        if not BCEnvironment.FindSet() then
            exit;

        if ShowProgressDialog and GuiAllowed then begin
            TotalCount := BCEnvironment.Count();
            ProgressDialog.Open(ProcessingMsg);
            ProgressDialog.Update(2, TotalCount);
        end;

        repeat
            if ShowProgressDialog and GuiAllowed then begin
                ProcessedCount += 1;
                ProgressDialog.Update(1, ProcessedCount);
                ProgressDialog.Update(3, Round(ProcessedCount / TotalCount * 10000, 1));
            end;
            GetAvailableAppUpdates(BCEnvironment, false);
        until BCEnvironment.Next() = 0;

        if ShowProgressDialog and GuiAllowed then
            ProgressDialog.Close();
    end;

    procedure GetAvailableAppUpdates(var BCEnvironment: Record "D4P BC Environment"; ShowMessage: Boolean)
    var
        InstalledApp: Record "D4P BC Installed App";
        BCTenant: Record "D4P BC Tenant";
        appId: Guid;
        JsonArray: JsonArray;
        JsonObjectLoop: JsonObject;
        JsonResponse: JsonObject;
        JsonToken: JsonToken;
        JsonTokenLoop: JsonToken;
        JsonValue: JsonValue;
        AvailableUpdatesFetchedMsg: Label 'Available updates for the selected environment have been fetched successfully.';
        FailedToFetchErr: Label 'Failed to fetch data from Endpoint: %1', Comment = '%1 = Error message';
        NoAvailableUpdatesMsg: Label 'No available updates found for the selected environment.';
        appVersion: Text;
    begin
        BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID");

        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Get(
            '/applications/businesscentral/environments/' + BCEnvironment.Name + '/apps/availableUpdates', JsonResponse) then
            Error(FailedToFetchErr, Format(JsonResponse));

        if JsonResponse.Get('value', JsonToken) then begin
            JsonArray := JsonToken.AsArray();

            foreach JsonTokenLoop in JsonArray do begin
                JsonObjectLoop := JsonTokenLoop.AsObject();
                if JsonObjectLoop.Get('appId', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    appId := JsonValue.AsText();
                end;
                // if JsonObjectLoop.Get('name', JsonTokenLoop) then begin
                //     JsonValue := JsonTokenLoop.AsValue();
                //     appName := JsonValue.AsText();
                // end;
                // if JsonObjectLoop.Get('publisher', JsonTokenLoop) then begin
                //     JsonValue := JsonTokenLoop.AsValue();
                //     appPublisher := JsonValue.AsText();
                // end;
                if JsonObjectLoop.Get('version', JsonTokenLoop) then begin
                    JsonValue := JsonTokenLoop.AsValue();
                    appVersion := JsonValue.AsText();
                end;
                //Update the app entry
                if InstalledApp.Get(BCTenant."Customer No.", BCTenant."Tenant ID", BCEnvironment.Name, appId) then begin
                    InstalledApp."Available Update Version" := appVersion;
                    InstalledApp.Modify();
                end;
            end;
            if ShowMessage and GuiAllowed then
                Message(AvailableUpdatesFetchedMsg);
        end
        else
            if ShowMessage and GuiAllowed then
                Message(NoAvailableUpdatesMsg);
    end;

    procedure UpdateApp(var BCEnvironment: Record "D4P BC Environment"; AppId: Guid; showNotification: Boolean)
    var
        InstalledApp: Record "D4P BC Installed App";
        BCTenant: Record "D4P BC Tenant";
        AppUpdateNotification: Notification;
        JsonObject: JsonObject;
        AppNotFoundErr: Label 'App not found';
        AppUpdateScheduledMsg: Label 'App %1 update to version %2 successfully scheduled.', Comment = '%1 = App Name, %2 = Version';
        FailedToUpdateErr: Label 'Failed to update app: %1', Comment = '%1 = Error message';
        NoUpdateAvailableErr: Label 'No update available for this app';
        ResponseText: Text;
    begin
        BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID");

        if not InstalledApp.Get(BCTenant."Customer No.", BCTenant."Tenant ID", BCEnvironment.Name, AppId) then
            Error(AppNotFoundErr);

        if InstalledApp."Available Update Version" = '' then
            Error(NoUpdateAvailableErr);

        JsonObject.Add('useEnvironmentUpdateWindow', false);
        JsonObject.Add('targetVersion', InstalledApp."Available Update Version");
        JsonObject.Add('allowPreviewVersion', false);
        JsonObject.Add('installOrUpdateNeededDependencies', true);

        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Post(
            '/applications/businesscentral/environments/' + BCEnvironment.Name + '/apps/' + Format(AppId) + '/update',
            JsonObject, ResponseText)
        then
            Error(FailedToUpdateErr, ResponseText);

        if showNotification then begin
            AppUpdateNotification.Message := StrSubstNo(AppUpdateScheduledMsg, InstalledApp."App Name", InstalledApp."Available Update Version");
            AppUpdateNotification.Send();
        end else
            Message(AppUpdateScheduledMsg, InstalledApp."App Name", InstalledApp."Available Update Version");
    end;

    /// <summary>
    /// Schedules the installation of an AppSource app on every environment in SelectedEnvironment and shows a summary.
    /// Environments that are not active are skipped; failures are collected instead of stopping the run.
    /// </summary>
    procedure InstallAppSourceAppOnEnvironments(var SelectedEnvironment: Record "D4P BC Environment"; AppId: Guid; TargetVersion: Text; LanguageId: Text; UseEnvironmentUpdateWindow: Boolean; InstallOrUpdateNeededDependencies: Boolean)
    var
        ProgressDialog: Dialog;
        FailedCount: Integer;
        ProcessedCount: Integer;
        ScheduledCount: Integer;
        SkippedCount: Integer;
        TotalCount: Integer;
        ErrorMessage: Text;
        FailureDetails: TextBuilder;
        FailureLineTxt: Label '\%1: %2', Comment = '%1 = Environment Name, %2 = Error message';
        FailuresMsg: Label '%1\\Failures:%2', Comment = '%1 = Summary, %2 = Failure details';
        ProcessingMsg: Label 'Installing app on environment #1#### of #2####\Environment: #3####################', Comment = '%1 - Processed count, %2 - Total count, %3 - Environment name';
        SummaryMsg: Label 'Install requests scheduled: %1\Failed: %2\Skipped (not active): %3', Comment = '%1 = Scheduled count, %2 = Failed count, %3 = Skipped count';
        Summary: Text;
    begin
        if not SelectedEnvironment.FindSet() then
            exit;

        TotalCount := SelectedEnvironment.Count();
        if GuiAllowed then begin
            ProgressDialog.Open(ProcessingMsg);
            ProgressDialog.Update(2, TotalCount);
        end;

        repeat
            ProcessedCount += 1;
            if GuiAllowed then begin
                ProgressDialog.Update(1, ProcessedCount);
                ProgressDialog.Update(3, SelectedEnvironment.Name);
            end;

            if SelectedEnvironment.State <> 'Active' then
                SkippedCount += 1
            else
                if InstallAppSourceApp(SelectedEnvironment, AppId, TargetVersion, LanguageId, UseEnvironmentUpdateWindow, InstallOrUpdateNeededDependencies, ErrorMessage) then
                    ScheduledCount += 1
                else begin
                    FailedCount += 1;
                    FailureDetails.Append(StrSubstNo(FailureLineTxt, SelectedEnvironment.Name, ErrorMessage));
                end;
        until SelectedEnvironment.Next() = 0;

        if not GuiAllowed then
            exit;

        ProgressDialog.Close();
        Summary := StrSubstNo(SummaryMsg, ScheduledCount, FailedCount, SkippedCount);
        if FailedCount > 0 then
            Message(FailuresMsg, Summary, FailureDetails.ToText())
        else
            Message('%1', Summary);
    end;

    /// <summary>
    /// Schedules the installation of an AppSource (global) app on an environment through the Admin API.
    /// Returns false and the API error in ErrorMessage instead of raising an error, so callers can process multiple environments.
    /// </summary>
    procedure InstallAppSourceApp(var BCEnvironment: Record "D4P BC Environment"; AppId: Guid; TargetVersion: Text; LanguageId: Text; UseEnvironmentUpdateWindow: Boolean; InstallOrUpdateNeededDependencies: Boolean; var ErrorMessage: Text): Boolean
    var
        BCTenant: Record "D4P BC Tenant";
        JsonObject: JsonObject;
        ResponseText: Text;
    begin
        ErrorMessage := '';
        BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID");

        if TargetVersion <> '' then
            JsonObject.Add('targetVersion', TargetVersion);
        if LanguageId <> '' then
            JsonObject.Add('languageId', LanguageId);
        JsonObject.Add('useEnvironmentUpdateWindow', UseEnvironmentUpdateWindow);
        JsonObject.Add('allowPreviewVersion', false);
        JsonObject.Add('installOrUpdateNeededDependencies', InstallOrUpdateNeededDependencies);
        JsonObject.Add('acceptIsvEula', true);

        ClearLastError();
        if not TryPostInstallApp(BCTenant, BCEnvironment.Name, AppId, JsonObject, ResponseText) then begin
            ErrorMessage := GetLastErrorText();
            exit(false);
        end;
        exit(true);
    end;

    [TryFunction]
    local procedure TryPostInstallApp(BCTenant: Record "D4P BC Tenant"; EnvironmentName: Text; AppId: Guid; RequestBody: JsonObject; var ResponseText: Text)
    var
        FailedToInstallErr: Label 'Failed to install app: %1', Comment = '%1 = Error message';
    begin
        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Post(
            '/applications/businesscentral/environments/' + EnvironmentName + '/apps/' + Format(AppId, 0, 4) + '/install',
            RequestBody, ResponseText)
        then
            Error(FailedToInstallErr, GetApiErrorMessage(ResponseText));
    end;

    local procedure GetApiErrorMessage(ResponseText: Text): Text
    var
        ResponseJson: JsonObject;
        MessageToken: JsonToken;
    begin
        if ResponseJson.ReadFrom(ResponseText) then
            if ResponseJson.Get('message', MessageToken) then
                if MessageToken.IsValue() then
                    exit(MessageToken.AsValue().AsText());
        exit(ResponseText);
    end;

    procedure CreateNewBCEnvironment(var BCTenant: Record "D4P BC Tenant"; EnvironmentName: Text[100]; Localization: Code[2]; EnvironmentType: Enum "D4P Environment Type")
    var
        JsonObject: JsonObject;
        EnvironmentCreatedMsg: Label 'New environment %1 successfully created.', Comment = '%1 = Environment Name';
        FailedToCreateErr: Label 'Failed to create new environment: %1', Comment = '%1 = Error message';
        ResponseText: Text;
    begin
        JsonObject.Add('environmentType', Format(EnvironmentType));
        JsonObject.Add('countryCode', Localization);

        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Put(
            '/applications/businesscentral/environments/' + EnvironmentName,
            JsonObject, ResponseText)
        then
            Error(FailedToCreateErr, ResponseText);

        Message(EnvironmentCreatedMsg, EnvironmentName);
    end;

    procedure CopyBCEnvironment(var BCTenant: Record "D4P BC Tenant"; SourceEnvironmentName: Text[100]; NewEnvironmentName: Text[100]; NewEnvironmentType: Enum "D4P Environment Type"; ShowNotification: Boolean)
    var
        JsonObject: JsonObject;
        CopyEnvironmentScheduledMsg: Label 'Copy environment %1 to %2 successfully scheduled.', Comment = '%1 = Source Environment Name, %2 = Target Environment Name';
        FailedToCreateErr: Label 'Failed to create new environment: %1', Comment = '%1 = Error message';
        ResponseText: Text;
    begin
        JsonObject.Add('environmentName', NewEnvironmentName);
        JsonObject.Add('type', Format(NewEnvironmentType));

        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Post(
            '/applications/businesscentral/environments/' + SourceEnvironmentName + '/copy',
            JsonObject, ResponseText)
        then
            Error(FailedToCreateErr, ResponseText);

        if ShowNotification then
            Message(CopyEnvironmentScheduledMsg, SourceEnvironmentName, NewEnvironmentName);
    end;

    procedure RenameBCEnvironment(var BCTenant: Record "D4P BC Tenant"; SourceEnvironmentName: Text[100]; NewEnvironmentName: Text[100])
    var
        JsonObject: JsonObject;
        EnvironmentRenamedMsg: Label 'Environment %1 successfully renamed to %2.', Comment = '%1 = Old Environment Name, %2 = New Environment Name';
        FailedToRenameErr: Label 'Failed to rename environment: %1', Comment = '%1 = Error message';
        ResponseText: Text;
    begin
        JsonObject.Add('NewEnvironmentName', NewEnvironmentName);

        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Post(
            '/applications/businesscentral/environments/' + SourceEnvironmentName + '/rename/',
            JsonObject, ResponseText)
        then
            Error(FailedToRenameErr, ResponseText);

        Message(EnvironmentRenamedMsg, SourceEnvironmentName, NewEnvironmentName);
    end;

    procedure DeleteBCEnvironment(var BCTenant: Record "D4P BC Tenant"; EnvironmentName: Text[100])
    var
        EnvironmentMarkedForDeletionMsg: Label 'Environment %1 successfully marked for deletion.', Comment = '%1 = Environment Name';
        FailedToDeleteErr: Label 'Failed to delete environment: %1', Comment = '%1 = Error message';
        ErrorMessage: Text;
    begin
        if not TryDeleteBCEnvironment(BCTenant, EnvironmentName, ErrorMessage) then
            Error(FailedToDeleteErr, ErrorMessage);

        Message(EnvironmentMarkedForDeletionMsg, EnvironmentName);
    end;

    /// <summary>
    /// Marks a non-production environment for deletion through the Admin API without raising an error on an unsuccessful response.
    /// </summary>
    procedure TryDeleteBCEnvironment(var BCTenant: Record "D4P BC Tenant"; EnvironmentName: Text[100]; var ErrorMessage: Text): Boolean
    var
        BCEnvironment: Record "D4P BC Environment";
        EnvironmentNotFoundErr: Label 'Environment %1 was not found for this tenant and cannot be deleted.', Comment = '%1 = Environment Name';
        ProductionDeleteErr: Label 'Production environments cannot be deleted.';
    begin
        if not BCEnvironment.Get(BCTenant."Customer No.", BCTenant."Tenant ID", EnvironmentName) then begin
            ErrorMessage := StrSubstNo(EnvironmentNotFoundErr, EnvironmentName);
            exit(false);
        end;

        if BCEnvironment.Type = 'Production' then begin
            ErrorMessage := ProductionDeleteErr;
            exit(false);
        end;

        AdminAPIClient.SetTenant(BCTenant);
        exit(AdminAPIClient.Delete(
            '/applications/businesscentral/environments/' + EnvironmentName, ErrorMessage));
    end;

    procedure GetAvailableUpdates(var BCEnvironment: Record "D4P BC Environment"; var TempAvailableUpdate: Record "D4P BC Available Update" temporary; ShowProgressDialog: Boolean)
    var
        BCTenant: Record "D4P BC Tenant";
        ProgressDialog: Dialog;
        EntryNo: Integer;
        TotalUpdates: Integer;
        JsonArray: JsonArray;
        JsonExpectedAvailability: JsonObject;
        JsonObjectLoop: JsonObject;
        JsonResponse: JsonObject;
        JsonScheduleDetails: JsonObject;
        JsonToken: JsonToken;
        JsonTokenLoop: JsonToken;
        JsonValue: JsonValue;
        FailedToFetchErr: Label 'Failed to fetch available updates: %1', Comment = '%1 = Error message';
        FetchingUpdatesMsg: Label 'Fetching available updates...';
        ProcessingUpdateMsg: Label 'Processing update #1#### of #2####: #3####################', Comment = '%1 = index, %2 = total number of updates, %3 = Progress bar';
        Endpoint: Text;
    begin
        BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID");
        TempAvailableUpdate.Reset();
        TempAvailableUpdate.DeleteAll();

        // Show progress dialog
        if ShowProgressDialog then
            ProgressDialog.Open(FetchingUpdatesMsg);

        // Call Admin API to get available updates
        Endpoint := '/applications/' + BCEnvironment."Application Family" + '/environments/' + BCEnvironment.Name + '/updates';
        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Get(Endpoint, JsonResponse) then begin
            if ShowProgressDialog then
                ProgressDialog.Close();
            Error(FailedToFetchErr, Format(JsonResponse));
        end;

        if JsonResponse.Get('value', JsonToken) then begin
            JsonArray := JsonToken.AsArray();
            TotalUpdates := JsonArray.Count();
            EntryNo := 0;

            if TotalUpdates = 0 then begin
                if ShowProgressDialog then
                    ProgressDialog.Close();
                exit;
            end;

            if ShowProgressDialog then begin
                ProgressDialog.Close();
                ProgressDialog.Open(ProcessingUpdateMsg);
            end;

            foreach JsonTokenLoop in JsonArray do begin
                JsonObjectLoop := JsonTokenLoop.AsObject();
                EntryNo += 1;

                TempAvailableUpdate.Init();
                TempAvailableUpdate."Entry No." := EntryNo;

                // Update progress dialog
                if ShowProgressDialog then begin
                    ProgressDialog.Update(1, EntryNo);
                    ProgressDialog.Update(2, TotalUpdates);
                end;

                // Get target version
                if JsonObjectLoop.Get('targetVersion', JsonToken) then begin
                    JsonValue := JsonToken.AsValue();
                    TempAvailableUpdate."Target Version" := CopyStr(JsonValue.AsText(), 1, MaxStrLen(TempAvailableUpdate."Target Version"));
                    if ShowProgressDialog then
                        ProgressDialog.Update(3, TempAvailableUpdate."Target Version");
                end;

                // Get availability status
                if JsonObjectLoop.Get('available', JsonToken) then begin
                    JsonValue := JsonToken.AsValue();
                    TempAvailableUpdate.Available := JsonValue.AsBoolean();
                end;

                // Get selected status
                if JsonObjectLoop.Get('selected', JsonToken) then begin
                    JsonValue := JsonToken.AsValue();
                    TempAvailableUpdate.Selected := JsonValue.AsBoolean();
                end;

                // Get target version type
                if JsonObjectLoop.Get('targetVersionType', JsonToken) then begin
                    JsonValue := JsonToken.AsValue();
                    TempAvailableUpdate."Target Version Type" := CopyStr(JsonValue.AsText(), 1, MaxStrLen(TempAvailableUpdate."Target Version Type"));
                end;

                // Get schedule details if available (for released versions)
                if JsonObjectLoop.Get('scheduleDetails', JsonToken) then begin
                    JsonScheduleDetails := JsonToken.AsObject();

                    // Get selected date time
                    if JsonScheduleDetails.Get('selectedDateTime', JsonToken) then begin
                        JsonValue := JsonToken.AsValue();
                        if not JsonValue.IsNull() then
                            TempAvailableUpdate."Selected DateTime" := DT2Date(JsonValue.AsDateTime());
                    end;

                    // Get latest selectable date - try both field names (API inconsistency)
                    if JsonScheduleDetails.Get('latestSelectableDateTime', JsonToken) then begin
                        JsonValue := JsonToken.AsValue();
                        if not JsonValue.IsNull() then
                            TempAvailableUpdate."Latest Selectable Date" := DT2Date(JsonValue.AsDateTime());
                    end else
                        if JsonScheduleDetails.Get('latestSelectableDate', JsonToken) then begin
                            JsonValue := JsonToken.AsValue();
                            if not JsonValue.IsNull() then
                                TempAvailableUpdate."Latest Selectable Date" := DT2Date(JsonValue.AsDateTime());
                        end;

                    // Get ignore update window
                    if JsonScheduleDetails.Get('ignoreUpdateWindow', JsonToken) then begin
                        JsonValue := JsonToken.AsValue();
                        TempAvailableUpdate."Ignore Update Window" := JsonValue.AsBoolean();
                    end;

                    // Get rollout status
                    if JsonScheduleDetails.Get('rolloutStatus', JsonToken) then begin
                        JsonValue := JsonToken.AsValue();
                        TempAvailableUpdate."Rollout Status" := CopyStr(JsonValue.AsText(), 1, MaxStrLen(TempAvailableUpdate."Rollout Status"));
                    end;
                end;

                // Get expected availability if available (for unreleased versions)
                if JsonObjectLoop.Get('expectedAvailability', JsonToken) then begin
                    JsonExpectedAvailability := JsonToken.AsObject();

                    if JsonExpectedAvailability.Get('month', JsonToken) then begin
                        JsonValue := JsonToken.AsValue();
                        TempAvailableUpdate."Expected Month" := JsonValue.AsInteger();
                    end;

                    if JsonExpectedAvailability.Get('year', JsonToken) then begin
                        JsonValue := JsonToken.AsValue();
                        TempAvailableUpdate."Expected Year" := JsonValue.AsInteger();
                    end;
                end;

                TempAvailableUpdate.Insert();
            end;

            if ShowProgressDialog then
                ProgressDialog.Close();
        end else begin
            if ShowProgressDialog then
                ProgressDialog.Close();
        end;
    end;

    procedure SetTargetVersionForEnvironments(var BCEnvironment: Record "D4P BC Environment"; TargetVersion: Text[100]; SelectedDate: Date; ExpectedMonth: Integer; ExpectedYear: Integer)
    var
        TempAvailableUpdate: Record "D4P BC Available Update" temporary;
        ProgressDialog: Dialog;
        TotalCount: Integer;
        ProcessedCount: Integer;
        SucceededCount: Integer;
        FailedCount: Integer;
        FailureSummary: Text;
        FailedEnvironmentText: Label '%1: %2', Comment = '%1 = Environment Name, %2 = Error message';
        NoEnvironmentsSelectedErr: Label 'Select at least one environment.';
        VersionNotAvailableErr: Label 'Update version %1 is not available for environment %2.', Comment = '%1 = Target version, %2 = Environment Name';
        VersionNotSelectableErr: Label 'Update version %1 does not have a selectable date for environment %2.', Comment = '%1 = Target version, %2 = Environment Name';
        DateOutsideRangeErr: Label 'Selected date %1 is later than the latest selectable date %2 for environment %3.', Comment = '%1 = Selected date, %2 = Latest selectable date, %3 = Environment Name';
        DateTooEarlyErr: Label 'Selected date cannot be earlier than the current date.';
        ExpectedAvailabilityMismatchErr: Label 'Update version %1 has a different expected availability for environment %2.', Comment = '%1 = Target version, %2 = Environment Name';
        ProcessingMsg: Label '#1################################\Environment #2#### of #3####: #4#############################', Comment = '%1 = Phase, %2 = Index, %3 = Total environments, %4 = Environment name';
        ValidatingMsg: Label 'Step 1 of 2: Checking schedules';
        ApplyingMsg: Label 'Step 2 of 2: Applying schedules';
        SuccessMsg: Label 'Update version %1 was applied to %2 environment(s).', Comment = '%1 = Target version, %2 = Number of successful environments';
        PartialSuccessMsg: Label 'Update version %1 was applied to %2 environment(s); %3 failed: %4', Comment = '%1 = Target version, %2 = Number of successful environments, %3 = Number of failed environments, %4 = Failure details';
    begin
        TotalCount := BCEnvironment.Count();
        if TotalCount = 0 then
            Error(NoEnvironmentsSelectedErr);

        if (SelectedDate <> 0D) and (SelectedDate < Today()) then
            Error(DateTooEarlyErr);

        // Validate the common choice against every environment before changing any of them.
        ProgressDialog.Open(ProcessingMsg);
        ProgressDialog.Update(1, ValidatingMsg);
        ProgressDialog.Update(3, TotalCount);
        if BCEnvironment.FindSet() then
            repeat
                ProcessedCount += 1;
                ProgressDialog.Update(2, ProcessedCount);
                ProgressDialog.Update(4, BCEnvironment.Name);
                GetAvailableUpdates(BCEnvironment, TempAvailableUpdate, false);
                TempAvailableUpdate.SetRange("Target Version", TargetVersion);
                if not TempAvailableUpdate.FindFirst() then
                    Error(VersionNotAvailableErr, TargetVersion, BCEnvironment.Name);

                if SelectedDate <> 0D then begin
                    if not TempAvailableUpdate.Available then
                        Error(VersionNotAvailableErr, TargetVersion, BCEnvironment.Name);
                    if TempAvailableUpdate."Latest Selectable Date" = 0D then
                        Error(VersionNotSelectableErr, TargetVersion, BCEnvironment.Name);
                    if SelectedDate > TempAvailableUpdate."Latest Selectable Date" then
                        Error(DateOutsideRangeErr, SelectedDate, TempAvailableUpdate."Latest Selectable Date", BCEnvironment.Name);
                end else
                    if (TempAvailableUpdate."Expected Month" <> ExpectedMonth) or (TempAvailableUpdate."Expected Year" <> ExpectedYear) then
                        Error(ExpectedAvailabilityMismatchErr, TargetVersion, BCEnvironment.Name);
            until BCEnvironment.Next() = 0;

        ProcessedCount := 0;
        ProgressDialog.Update(1, ApplyingMsg);
        if BCEnvironment.FindSet() then
            repeat
                ProcessedCount += 1;
                ProgressDialog.Update(2, ProcessedCount);
                ProgressDialog.Update(4, BCEnvironment.Name);

                if TryPatchTargetVersion(BCEnvironment, TargetVersion, SelectedDate) then begin
                    UpdateTargetVersionRecord(BCEnvironment, TargetVersion, SelectedDate, ExpectedMonth, ExpectedYear);
                    Commit();
                    SucceededCount += 1;
                end else begin
                    FailedCount += 1;
                    if FailureSummary <> '' then
                        FailureSummary += '; ';
                    FailureSummary += StrSubstNo(FailedEnvironmentText, BCEnvironment.Name, GetLastErrorText());
                end;
            until BCEnvironment.Next() = 0;
        ProgressDialog.Close();

        if FailedCount = 0 then
            Message(SuccessMsg, TargetVersion, SucceededCount)
        else
            Message(PartialSuccessMsg, TargetVersion, SucceededCount, FailedCount, FailureSummary);
    end;

    procedure SelectTargetVersion(var BCEnvironment: Record "D4P BC Environment"; TargetVersion: Text[100]; SelectedDate: Date; ExpectedMonth: Integer; ExpectedYear: Integer)
    var
        UpdateScheduledMsg: Label 'Update to version %1 successfully scheduled for %2.', Comment = '%1 = Version, %2 = Date';
        UpdateSelectedMsg: Label 'Update to version %1 successfully selected. Expected availability: %2/%3.', Comment = '%1 = Version, %2 = Month, %3 = Year';
    begin
        PatchTargetVersion(BCEnvironment, TargetVersion, SelectedDate);
        UpdateTargetVersionRecord(BCEnvironment, TargetVersion, SelectedDate, ExpectedMonth, ExpectedYear);

        if SelectedDate <> 0D then
            Message(UpdateScheduledMsg, TargetVersion, SelectedDate)
        else
            Message(UpdateSelectedMsg, TargetVersion, ExpectedMonth, ExpectedYear);
    end;

    [TryFunction]
    local procedure TryPatchTargetVersion(var BCEnvironment: Record "D4P BC Environment"; TargetVersion: Text[100]; SelectedDate: Date)
    begin
        PatchTargetVersion(BCEnvironment, TargetVersion, SelectedDate);
    end;

    local procedure PatchTargetVersion(var BCEnvironment: Record "D4P BC Environment"; TargetVersion: Text[100]; SelectedDate: Date)
    var
        BCSetup: Record "D4P BC Setup";
        BCTenant: Record "D4P BC Tenant";
        IsAvailable: Boolean;
        SelectedDateTime: DateTime;
        JsonObject: JsonObject;
        JsonScheduleDetails: JsonObject;
        FailedToSelectErr: Label 'Failed to select target version: %1', Comment = '%1 = Error message';
        Endpoint: Text;
        ResponseText: Text;
    begin
        BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID");
        BCSetup.Get();

        IsAvailable := (SelectedDate <> 0D);
        JsonObject.Add('selected', true);

        if IsAvailable then begin
            SelectedDateTime := CreateDateTime(SelectedDate, 0T);
            JsonScheduleDetails.Add('selectedDateTime', SelectedDateTime);
            JsonScheduleDetails.Add('ignoreUpdateWindow', false);
            JsonObject.Add('scheduleDetails', JsonScheduleDetails);
        end;

        if BCSetup."Debug Mode" then
            Message('DEBUG - Select Target Version Request:\Target Version: %1\Request Body: %2', TargetVersion, Format(JsonObject));

        Endpoint := '/applications/' + BCEnvironment."Application Family" + '/environments/' + BCEnvironment.Name + '/updates/' + TargetVersion;
        AdminAPIClient.SetTenant(BCTenant);
        if not AdminAPIClient.Patch(Endpoint, JsonObject, ResponseText) then
            Error(FailedToSelectErr, ResponseText);
    end;

    local procedure UpdateTargetVersionRecord(var BCEnvironment: Record "D4P BC Environment"; TargetVersion: Text[100]; SelectedDate: Date; ExpectedMonth: Integer; ExpectedYear: Integer)
    var
        SelectedDateTime: DateTime;
    begin
        BCEnvironment."Target Version" := TargetVersion;
        if SelectedDate <> 0D then begin
            SelectedDateTime := CreateDateTime(SelectedDate, 0T);
            BCEnvironment."Selected DateTime" := SelectedDateTime;
            BCEnvironment."Expected Availability" := '';
        end else begin
            BCEnvironment."Selected DateTime" := 0DT;
            BCEnvironment."Expected Availability" := Format(ExpectedYear) + '/' + PadStr('', 2 - StrLen(Format(ExpectedMonth)), '0') + Format(ExpectedMonth);
        end;
        BCEnvironment.Modify();
    end;

    procedure SetApplicationInsightsConnectionString(var BCEnvironment: Record "D4P BC Environment")
    var
        BCTenant: Record "D4P BC Tenant";
        IsRemoving: Boolean;
        JsonObject: JsonObject;
        ConnectionStringRemovedMsg: Label 'Application Insights connection string successfully removed for environment %1.', Comment = '%1 = Environment Name';
        ConnectionStringSetMsg: Label 'Application Insights connection string successfully set for environment %1.', Comment = '%1 = Environment Name';
        FailedToSetKeyErr: Label 'Failed to set Application Insights key: %1', Comment = '%1 = Error message';
        Endpoint: Text;
        ResponseText: Text;
    begin
        BCTenant.Get(BCEnvironment."Customer No.", BCEnvironment."Tenant ID");

        // Determine if we're removing (empty string) or setting the key
        IsRemoving := (BCEnvironment."Application Insights String" = '');

        // Create JSON request body
        JsonObject.Add('key', BCEnvironment."Application Insights String");

        // Call Admin API to set Application Insights key
        Endpoint := '/applications/businesscentral/environments/' + BCEnvironment.Name + '/settings/appinsightskey';
        AdminAPIClient.SetTenant(BCTenant);
        if AdminAPIClient.Post(Endpoint, JsonObject, ResponseText) then begin
            if IsRemoving then
                Message(ConnectionStringRemovedMsg, BCEnvironment.Name)
            else
                Message(ConnectionStringSetMsg, BCEnvironment.Name);
        end else
            Error(FailedToSetKeyErr, ResponseText);
    end;
}
