//Item line of a consolidated order. An item line (item + changed unit price + unit price) is unique within the group,
//it moves between the Knapp / Manual orders of the group when it becomes Knapp / Manual.
table 90801 "PC Consolidated Order Line"
{
    Caption = 'PC Consolidated Order Line';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Header Entry No."; Integer)
        {
            Caption = 'Header Entry No.';
            TableRelation = "PC Consolidated Order"."Entry No.";
        }
        field(2; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(3; "Item No."; Code[20])
        {
            Caption = 'Item No.';
            TableRelation = Item."No.";
        }
        field(4; Quantity; Decimal)
        {
            Caption = 'Quantity';
            DecimalPlaces = 0 : 5;
        }
        field(5; "Changed UnitPrice"; Boolean)
        {
            Caption = 'Changed UnitPrice';
        }
        field(6; "Unit Price"; Decimal)
        {
            Caption = 'Unit Price';
        }
        //Below fields are taken from the first web order added to this line (same as the OChannel temporary logic)
        field(7; "Unit Volume"; Decimal)
        {
            Caption = 'Unit Volume';
        }
        field(8; "Special Order"; Boolean)
        {
            Caption = 'Special Order';
        }
        field(9; "Shipment Date"; Date)
        {
            Caption = 'Shipment Date';
        }
        field(10; "Order Date"; Date)
        {
            Caption = 'Order Date';
        }
        field(11; "First Web Order No."; Code[250])
        {
            Caption = 'First Web Order No.';
        }
        field(12; "Knapp Line"; Boolean)
        {
            Caption = 'Knapp Line';
        }
        field(13; "Group Entry No."; Integer)
        {
            Caption = 'Group Entry No.';
        }
        //The group is compared and closed, the line is not used for consolidation any more
        field(14; Closed; Boolean)
        {
            Caption = 'Closed';
        }
        //Comparison with the Sales Orders created by the OChannel process for the web orders of the group
        field(15; "SO Quantity"; Decimal)
        {
            Caption = 'SO Quantity';
            DecimalPlaces = 0 : 5;
        }
        field(16; "Compare Result"; Option)
        {
            Caption = 'Compare Result';
            OptionMembers = " ",Match,Different,"Not on Sales Order","Skipped (no Gen. Prod. Posting Group)";
            OptionCaption = ' ,Match,Different,Not on Sales Order,Skipped (no Gen. Prod. Posting Group)';
        }
        field(20; "Item Description"; Text[100])
        {
            Caption = 'Item Description';
            FieldClass = FlowField;
            CalcFormula = lookup(Item.Description where("No." = field("Item No.")));
            Editable = false;
        }
        field(21; "No. of Web Order Lines"; Integer)
        {
            Caption = 'No. of Web Order Lines';
            FieldClass = FlowField;
            CalcFormula = count("PC Consol. Web Order Link" where("Header Entry No." = field("Header Entry No."), "Line No." = field("Line No.")));
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Header Entry No.", "Line No.")
        {
            Clustered = true;
        }
        key(Key2; "Group Entry No.", "Item No.", "Changed UnitPrice", "Unit Price")
        {
        }
    }
}
