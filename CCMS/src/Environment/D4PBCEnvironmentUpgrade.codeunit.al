namespace D4P.CCMS.Environment;

codeunit 62028 "D4P BC Environment Upgrade"
{
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    begin
        UpdateEnvironmentDerivedFields();
    end;

    local procedure UpdateEnvironmentDerivedFields()
    var
        BCEnvironment: Record "D4P BC Environment";
    begin
        if not BCEnvironment.FindSet(true) then
            exit;
        repeat
            BCEnvironment.UpdateSortingCustomerName();
            BCEnvironment.UpdateEnvironmentVersion();
            BCEnvironment.Modify();
        until BCEnvironment.Next() = 0;
    end;
}
