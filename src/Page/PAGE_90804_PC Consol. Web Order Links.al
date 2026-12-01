//Web order lines of the parallel consolidated orders
page 90804 "PC Consol. Web Order Links"
{
    Caption = 'Parallel Consolidated Web Order Lines';
    PageType = List;
    SourceTable = "PC Consol. Web Order Link";
    UsageCategory = None;
    ApplicationArea = All;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Group)
            {
                field("Web Order No."; Rec."Web Order No.")
                {
                    ApplicationArea = All;
                }
                field("Trade Partner Code"; Rec."Trade Partner Code")
                {
                    ApplicationArea = All;
                }
                field("Web Order Created At"; Rec."Web Order Created At")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies when the web order was created. It is checked against the PC release cut-off time of the shipping agent.';
                }
                field("Item No."; Rec."Item No.")
                {
                    ApplicationArea = All;
                }
                field(Quantity; Rec.Quantity)
                {
                    ApplicationArea = All;
                }
                field("Header Entry No."; Rec."Header Entry No.")
                {
                    ApplicationArea = All;
                    Caption = 'Consolidated Order Entry No.';
                }
            }
        }
    }
}
