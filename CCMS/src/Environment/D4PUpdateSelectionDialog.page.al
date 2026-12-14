namespace D4P.CCMS.Environment;

page 62025 "D4P Update Selection Dialog"
{
    Caption = 'Select Update Version';
    PageType = StandardDialog;
    SourceTable = "D4P BC Available Update";
    SourceTableTemporary = true;
    ApplicationArea = All;
    Editable = true;
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = true;

    layout
    {
        area(Content)
        {
            repeater(Updates)
            {
                Caption = 'Available Updates';
                field(Selected; Rec.Selected)
                {
                    StyleExpr = RowStyleExpr;

                    trigger OnValidate()
                    begin
                        HandleSelectedChange();
                        CurrPage.Update(true);
                    end;
                }
                field("Target Version"; Rec."Target Version")
                {
                    Editable = false;
                    StyleExpr = RowStyleExpr;
                }
                field(Available; Rec.Available)
                {
                    Editable = false;
                    StyleExpr = RowStyleExpr;
                }
                field("Scheduled Date"; Rec."Selected DateTime")
                {
                    Caption = 'Currently Scheduled Date';
                    ToolTip = 'Specifies the date the update is currently scheduled for.';
                    Editable = false;
                    StyleExpr = RowStyleExpr;
                }
                field("Selected Date"; Rec."User Selected Date")
                {
                    Caption = 'New Scheduled Date';
                    Editable = DateFieldEditable;
                    StyleExpr = RowStyleExpr;

                    trigger OnValidate()
                    begin
                        ValidateSelectedDate();
                        if not Rec.Selected then begin
                            Rec.Selected := true;
                            HandleSelectedChange();
                        end;
                        CurrPage.Update(true);
                    end;
                }
                field("Latest Selectable Date"; Rec."Latest Selectable Date")
                {
                    Editable = false;
                    StyleExpr = RowStyleExpr;
                }
                field("Rollout Status"; Rec."Rollout Status")
                {
                    Editable = false;
                    StyleExpr = RowStyleExpr;
                }
                field("Expected Month"; Rec."Expected Month")
                {
                    Editable = false;
                    StyleExpr = RowStyleExpr;
                }
                field("Expected Year"; Rec."Expected Year")
                {
                    Editable = false;
                    StyleExpr = RowStyleExpr;
                }
            }
        }
    }

    var
        DateFieldEditable: Boolean;
        DateTooEarlyErr: Label 'The new scheduled date cannot be earlier than today.';
        DateTooLateErr: Label 'The new scheduled date cannot be later than the latest selectable date %1.', Comment = '%1 = Latest selectable date';
        DateRequiredErr: Label 'Enter a new scheduled date for update version %1.', Comment = '%1 = Target version';
        NoVersionSelectedErr: Label 'Select an update version.';
        RowStyleExpr: Text;

    trigger OnAfterGetRecord()
    begin
        SetRowState();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SetRowState();
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    var
        TempUpdate: Record "D4P BC Available Update" temporary;
    begin
        if CloseAction <> Action::OK then
            exit(true);

        if not FindSelectedUpdate(TempUpdate) then
            Error(NoVersionSelectedErr);

        if IsDateSelectable(TempUpdate) then begin
            if TempUpdate."User Selected Date" = 0D then
                Error(DateRequiredErr, TempUpdate."Target Version");
            CheckDateInRange(TempUpdate);
        end;
        exit(true);
    end;

    local procedure SetRowState()
    begin
        DateFieldEditable := IsDateSelectable(Rec);
        if Rec.Selected then
            RowStyleExpr := Format(PageStyle::Favorable)
        else
            RowStyleExpr := Format(PageStyle::Standard);
    end;

    local procedure IsDateSelectable(AvailableUpdate: Record "D4P BC Available Update"): Boolean
    begin
        exit(AvailableUpdate.Available and (AvailableUpdate."Latest Selectable Date" <> 0D));
    end;

    local procedure ValidateSelectedDate()
    begin
        if Rec."User Selected Date" = 0D then
            exit;
        CheckDateInRange(Rec);
    end;

    local procedure CheckDateInRange(AvailableUpdate: Record "D4P BC Available Update")
    begin
        if AvailableUpdate."User Selected Date" < Today() then
            Error(DateTooEarlyErr);
        if (AvailableUpdate."Latest Selectable Date" <> 0D) and (AvailableUpdate."User Selected Date" > AvailableUpdate."Latest Selectable Date") then
            Error(DateTooLateErr, AvailableUpdate."Latest Selectable Date");
    end;

    local procedure HandleSelectedChange()
    var
        TempUpdate: Record "D4P BC Available Update" temporary;
    begin
        if not Rec.Selected then
            exit;

        TempUpdate.Copy(Rec, true);
        TempUpdate.Reset();
        TempUpdate.SetFilter("Entry No.", '<>%1', Rec."Entry No.");
        TempUpdate.SetRange(Selected, true);
        TempUpdate.ModifyAll(Selected, false);
    end;

    local procedure FindSelectedUpdate(var TempUpdate: Record "D4P BC Available Update" temporary): Boolean
    begin
        TempUpdate.Copy(Rec, true);
        TempUpdate.Reset();
        TempUpdate.SetRange(Selected, true);
        exit(TempUpdate.FindFirst());
    end;

    procedure GetSelectedVersion(var TargetVersion: Text[100]; var SelectedDate: Date; var ExpectedMonth: Integer; var ExpectedYear: Integer)
    var
        TempUpdate: Record "D4P BC Available Update" temporary;
    begin
        if not FindSelectedUpdate(TempUpdate) then
            TempUpdate := Rec;
        TargetVersion := TempUpdate."Target Version";
        if IsDateSelectable(TempUpdate) then
            SelectedDate := TempUpdate."User Selected Date"
        else
            SelectedDate := 0D;
        ExpectedMonth := TempUpdate."Expected Month";
        ExpectedYear := TempUpdate."Expected Year";
    end;

    procedure SetData(var TempSourceUpdate: Record "D4P BC Available Update" temporary)
    begin
        TempSourceUpdate.Reset();
        if TempSourceUpdate.FindSet() then
            repeat
                Rec := TempSourceUpdate;
                if (Rec."User Selected Date" = 0D) and IsDateSelectable(Rec) then
                    Rec."User Selected Date" := GetDefaultDate(Rec);
                Rec.Insert();
            until TempSourceUpdate.Next() = 0;
    end;

    local procedure GetDefaultDate(AvailableUpdate: Record "D4P BC Available Update"): Date
    begin
        // Start from the currently scheduled date so the user only changes what they need
        if (AvailableUpdate."Selected DateTime" >= Today()) and (AvailableUpdate."Selected DateTime" <= AvailableUpdate."Latest Selectable Date") then
            exit(AvailableUpdate."Selected DateTime");
        if Today() <= AvailableUpdate."Latest Selectable Date" then
            exit(AvailableUpdate."Latest Selectable Date");
        exit(0D);
    end;
}
