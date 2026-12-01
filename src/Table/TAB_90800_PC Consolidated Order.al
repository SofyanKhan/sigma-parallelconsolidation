//One record per future Sales Order (consolidated order = sales order, 1:1). Filled during the day by the "PC Consolidation Job".
//Group = Customer, Ship-to, Location, Shipping Agent, Service (Single Order trade partners: one group per web order).
//Trade Partner is not part of the group (same as codeunit 90066): a Consolidate Order group can hold web orders of several trade partners.
//Within a group the orders are split with the same logic as OChannel codeunit 90066 "Create Consolidate SO":
//Manual / Knapp, Changed UnitPrice yes / no, Knapp orders in batches of "Knapp Consolidation Counter" lines (30 if blank).
//No Sales Order is created here: after the OChannel Process Web Orders job has created the Sales Orders, the group is compared
//with those Sales Orders and closed (Status = Compared).
table 90800 "PC Consolidated Order"
{
    Caption = 'PC Consolidated Order';
    DataClassification = CustomerContent;
    LookupPageId = "PC Consolidated Order List";
    DrillDownPageId = "PC Consolidated Order List";

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
            AutoIncrement = true;
        }
        field(2; "Process Order Type"; Option)
        {
            Caption = 'Process Order Type';
            OptionMembers = "Internal Pick","Single Order","Consolidate Order";
        }
        //Trade partner of the first web order of the group (a Consolidate Order group can hold several trade partners)
        field(3; "Trade Partner Code"; Code[20])
        {
            Caption = 'Trade Partner Code';
        }
        //Only used for Single Order (one group per web order)
        field(4; "Web Order No."; Code[250])
        {
            Caption = 'Web Order No.';
        }
        field(5; "Sell-to Customer No."; Code[20])
        {
            Caption = 'Sell-to Customer No.';
            TableRelation = Customer."No.";
        }
        field(6; "Ship-to Code"; Code[10])
        {
            Caption = 'Ship-to Code';
        }
        field(7; "Location Code"; Code[20])
        {
            Caption = 'Location Code';
        }
        field(8; "Shipping Agent Code"; Code[10])
        {
            Caption = 'Shipping Agent Code';
        }
        field(9; "Shipping Agent Service Code"; Code[250])
        {
            Caption = 'Shipping Agent Service Code';
        }
        field(10; "Created At"; DateTime)
        {
            Caption = 'Created At';
        }
        field(11; "Last Updated At"; DateTime)
        {
            Caption = 'Last Updated At';
        }
        field(12; "Group Entry No."; Integer)
        {
            Caption = 'Group Entry No.';
        }
        field(13; "Knapp Order"; Boolean)
        {
            Caption = 'Knapp Order';
        }
        field(14; "Changed UnitPrice"; Boolean)
        {
            Caption = 'Changed UnitPrice';
        }
        //0 = Manual order, 1, 2, 3.. = Knapp batch
        field(15; "Batch No."; Integer)
        {
            Caption = 'Batch No.';
        }
        //Maintained by the code, used to find the Knapp batch with room
        field(16; "Line Count"; Integer)
        {
            Caption = 'Line Count';
        }
        field(17; "Knapp Customer"; Boolean)
        {
            Caption = 'Knapp Customer';
        }
        field(18; "Knapp Route"; Boolean)
        {
            Caption = 'Knapp Route';
        }
        //Open = still consolidating. Compared = the Sales Orders of the group are created and compared.
        field(19; Status; Option)
        {
            Caption = 'Status';
            OptionMembers = Open,Compared;
            OptionCaption = 'Open,Compared';
        }
        //Result of the group (all consolidated orders of the group get the same result)
        field(20; "Compare Result"; Option)
        {
            Caption = 'Compare Result';
            OptionMembers = " ",Match,Different,"No Sales Order";
            OptionCaption = ' ,Match,Different,No Sales Order';
        }
        //Sales Order with exactly the same items and quantities as this consolidated order (blank if none)
        field(21; "Matched Sales Order No."; Code[20])
        {
            Caption = 'Matched Sales Order No.';
        }
        field(22; "Group Sales Orders"; Integer)
        {
            Caption = 'Group Sales Orders';
            ToolTip = 'Specifies how many sales orders the OChannel process created for the web orders of this group.';
        }
        field(23; "Group Consolidated Orders"; Integer)
        {
            Caption = 'Group Consolidated Orders';
        }
        field(24; "Compare Remark"; Text[250])
        {
            Caption = 'Compare Remark';
        }
        field(25; "Compared At"; DateTime)
        {
            Caption = 'Compared At';
        }
        //PC Release Cut-off Time of the Shipping Agent: web orders created after it are consolidated from the next day on
        field(36; "Release Cut-off Time"; Time)
        {
            Caption = 'Release Cut-off Time';
            FieldClass = FlowField;
            CalcFormula = lookup("Shipping Agent"."PC Release Cut-off Time" where(Code = field("Shipping Agent Code")));
            Editable = false;
        }
        field(30; "Sell-to Customer Name"; Text[100])
        {
            Caption = 'Sell-to Customer Name';
            FieldClass = FlowField;
            CalcFormula = lookup(Customer.Name where("No." = field("Sell-to Customer No.")));
            Editable = false;
        }
        field(31; "No. of Lines"; Integer)
        {
            Caption = 'No. of Lines';
            FieldClass = FlowField;
            CalcFormula = count("PC Consolidated Order Line" where("Header Entry No." = field("Entry No.")));
            Editable = false;
        }
        field(32; "Total Quantity"; Decimal)
        {
            Caption = 'Total Quantity';
            FieldClass = FlowField;
            CalcFormula = sum("PC Consolidated Order Line".Quantity where("Header Entry No." = field("Entry No.")));
            Editable = false;
            DecimalPlaces = 0 : 5;
        }
        field(33; "No. of Web Order Lines"; Integer)
        {
            Caption = 'No. of Web Order Lines';
            FieldClass = FlowField;
            CalcFormula = count("PC Consol. Web Order Link" where("Header Entry No." = field("Entry No.")));
            Editable = false;
        }
        //Same as Interim Sales Header "Departure Time": from the shipping agent service (route) of the group.
        //The Process Web Orders jobs filter on it, so the same filter on this list shows which consolidated orders a job takes.
        field(35; "Departure Time"; Time)
        {
            Caption = 'Departure Time';
            FieldClass = FlowField;
            CalcFormula = lookup("Shipping Agent Services"."Departure Time" where("Shipping Agent Code" = field("Shipping Agent Code"), Code = field("Shipping Agent Service Code")));
            Editable = false;
        }
        field(34; "Total SO Quantity"; Decimal)
        {
            Caption = 'Total SO Quantity';
            FieldClass = FlowField;
            CalcFormula = sum("PC Consolidated Order Line"."SO Quantity" where("Header Entry No." = field("Entry No.")));
            Editable = false;
            DecimalPlaces = 0 : 5;
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(Key2; "Sell-to Customer No.", "Ship-to Code", "Location Code", "Shipping Agent Code", "Shipping Agent Service Code")
        {
        }
        key(Key3; "Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.")
        {
        }
    }

    trigger OnDelete()
    var
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
    begin
        L_PCConsolidatedOrderLine.SetRange("Header Entry No.", Rec."Entry No.");
        if not L_PCConsolidatedOrderLine.IsEmpty then
            L_PCConsolidatedOrderLine.DeleteAll();

        L_PCConsolWebOrderLink.SetCurrentKey("Header Entry No.", "Line No.");
        L_PCConsolWebOrderLink.SetRange("Header Entry No.", Rec."Entry No.");
        if not L_PCConsolWebOrderLink.IsEmpty then
            L_PCConsolWebOrderLink.DeleteAll();
    end;
}
