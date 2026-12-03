namespace D4P.CCMS.Extension;

page 62050 "D4P Install App Dialog"
{
    PageType = StandardDialog;
    Caption = 'Install AppSource App';
    ApplicationArea = All;

    layout
    {
        area(Content)
        {
            field(SelectedEnvironmentCountField; SelectedEnvironmentCount)
            {
                Caption = 'Selected Environments';
                Editable = false;
                ToolTip = 'Specifies the number of environments the app will be installed on.';
            }
            group(App)
            {
                Caption = 'App';
                field(AppIdField; AppId)
                {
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
                    Caption = 'App Name';
                    Editable = false;
                    ToolTip = 'Specifies the name of the app selected through the lookup.';
                }
                field(TargetVersionField; TargetVersion)
                {
                    Caption = 'Target Version';
                    ToolTip = 'Specifies the app version to install. Leave blank to install the latest available version.';
                }
                field(LanguageIdField; LanguageId)
                {
                    Caption = 'Language';
                    ToolTip = 'Specifies the language code of the app installation, for example en-US. Leave blank to use the default.';
                }
            }
            group(Options)
            {
                Caption = 'Options';
                field(UseEnvironmentUpdateWindowField; UseEnvironmentUpdateWindow)
                {
                    Caption = 'Use Environment Update Window';
                    ToolTip = 'Specifies whether the installation is scheduled to run during the environment update window instead of immediately.';
                }
                field(InstallDependenciesField; InstallDependencies)
                {
                    Caption = 'Install or Update Dependencies';
                    ToolTip = 'Specifies whether app dependencies are installed or updated automatically.';
                }
                field(AcceptIsvEulaField; AcceptIsvEula)
                {
                    Caption = 'Accept ISV EULA and Terms';
                    ToolTip = 'Specifies that you accept the app provider''s end-user license agreement, terms of use, and privacy policy, and the Microsoft Marketplace terms. Required to install the app.';
                }
            }
        }
    }

    trigger OnInit()
    begin
        InstallDependencies := true;
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    var
        AppIdRequiredErr: Label 'Specify the ID of the app to install.';
        EulaNotAcceptedErr: Label 'You must accept the ISV EULA and terms to install the app.';
    begin
        if CloseAction <> Action::OK then
            exit(true);
        if IsNullGuid(AppId) then
            Error(AppIdRequiredErr);
        if not AcceptIsvEula then
            Error(EulaNotAcceptedErr);
        exit(true);
    end;

    procedure SetSelectedEnvironmentCount(NewSelectedEnvironmentCount: Integer)
    begin
        SelectedEnvironmentCount := NewSelectedEnvironmentCount;
    end;

    procedure GetInstallOptions(var NewAppId: Guid; var NewTargetVersion: Text; var NewLanguageId: Text; var NewUseEnvironmentUpdateWindow: Boolean; var NewInstallDependencies: Boolean)
    begin
        NewAppId := AppId;
        NewTargetVersion := TargetVersion;
        NewLanguageId := LanguageId;
        NewUseEnvironmentUpdateWindow := UseEnvironmentUpdateWindow;
        NewInstallDependencies := InstallDependencies;
    end;

    var
        AppId: Guid;
        AcceptIsvEula: Boolean;
        InstallDependencies: Boolean;
        UseEnvironmentUpdateWindow: Boolean;
        SelectedEnvironmentCount: Integer;
        AppName: Text[250];
        LanguageId: Text[10];
        TargetVersion: Text[50];
}
