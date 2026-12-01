//One record per web order line added into the consolidation (insert only). Used to check fast if a web order is consolidated
//without touching the OChannel Interim tables, and to find the web orders / Sales Orders of a consolidated order.
table 90802 "PC Consol. Web Order Link"
{
    Caption = 'PC Consolidated Web Order Line';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Web Order No."; Code[250])
        {
            Caption = 'Web Order No.';
        }
        field(2; "Web Order Line No."; Integer)
        {
            Caption = 'Web Order Line No.';
        }
        field(3; "Header Entry No."; Integer)
        {
            Caption = 'Header Entry No.';
            TableRelation = "PC Consolidated Order"."Entry No.";
        }
        field(4; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(5; "Item No."; Code[20])
        {
            Caption = 'Item No.';
        }
        field(6; Quantity; Decimal)
        {
            Caption = 'Quantity';
            DecimalPlaces = 0 : 5;
        }
        field(7; "Trade Partner Code"; Code[20])
        {
            Caption = 'Trade Partner Code';
        }
        field(8; "Created At"; DateTime)
        {
            Caption = 'Created At';
        }
        //SystemCreatedAt of the web order (Interim Sales Header), checked against the PC Release Cut-off Time
        field(9; "Web Order Created At"; DateTime)
        {
            Caption = 'Web Order Created At';
        }
    }

    keys
    {
        key(PK; "Web Order No.", "Web Order Line No.")
        {
            Clustered = true;
        }
        key(Key2; "Header Entry No.", "Line No.")
        {
        }
    }
}
