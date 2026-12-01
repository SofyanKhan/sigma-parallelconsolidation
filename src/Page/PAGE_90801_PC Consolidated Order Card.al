//Parallel consolidated order with its lines and the result of the comparison with the Sales Orders
page 90801 "PC Consolidated Order Card"
{
    Caption = 'Parallel Consolidated Order';
    PageType = Document;
    SourceTable = "PC Consolidated Order";
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    RefreshOnActivate = true;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';
                field("Entry No."; Rec."Entry No.")
                {
                    ApplicationArea = All;
                }
                field(OrderType; G_OrderType)
                {
                    ApplicationArea = All;
                    Caption = 'Order Type';
                    StyleExpr = G_OrderTypeStyle;
                }
                field("Trade Partner Code"; Rec."Trade Partner Code")
                {
                    ApplicationArea = All;
                }
                field("Sell-to Customer No."; Rec."Sell-to Customer No.")
                {
                    ApplicationArea = All;
                }
                field("Sell-to Customer Name"; Rec."Sell-to Customer Name")
                {
                    ApplicationArea = All;
                }
                field("Shipping Agent Code"; Rec."Shipping Agent Code")
                {
                    ApplicationArea = All;
                }
                field("Shipping Agent Service Code"; Rec."Shipping Agent Service Code")
                {
                    ApplicationArea = All;
                }
                field("Departure Time"; Rec."Departure Time")
                {
                    ApplicationArea = All;
                }
                field("Release Cut-off Time"; Rec."Release Cut-off Time")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the PC release cut-off time of the shipping agent. Web orders created after this time are consolidated from the next day on.';
                }
                field("No. of Lines"; Rec."No. of Lines")
                {
                    ApplicationArea = All;
                }
                field("Total Quantity"; Rec."Total Quantity")
                {
                    ApplicationArea = All;
                }
                field(Status; Rec.Status)
                {
                    ApplicationArea = All;
                }
            }
            group(Comparison)
            {
                Caption = 'Comparison with Sales Orders';
                field("Compare Result"; Rec."Compare Result")
                {
                    ApplicationArea = All;
                }
                field("Matched Sales Order No."; Rec."Matched Sales Order No.")
                {
                    ApplicationArea = All;
                }
                field("Total SO Quantity"; Rec."Total SO Quantity")
                {
                    ApplicationArea = All;
                }
                field("Group Consolidated Orders"; Rec."Group Consolidated Orders")
                {
                    ApplicationArea = All;
                }
                field("Group Sales Orders"; Rec."Group Sales Orders")
                {
                    ApplicationArea = All;
                }
                field("Compare Remark"; Rec."Compare Remark")
                {
                    ApplicationArea = All;
                    MultiLine = true;
                }
                field("Compared At"; Rec."Compared At")
                {
                    ApplicationArea = All;
                }
            }
            part(Lines; "PC Consolidated Order Subform")
            {
                ApplicationArea = All;
                SubPageLink = "Header Entry No." = field("Entry No.");
                UpdatePropagation = Both;
            }
        }
    }

    actions
    {
        area(Navigation)
        {
            action(GroupOrders)
            {
                ApplicationArea = All;
                Caption = 'Orders of this Group';
                Image = AllLines;
                RunObject = page "PC Consolidated Order List";
                RunPageLink = "Group Entry No." = field("Group Entry No.");
            }
            action(WebOrderLinks)
            {
                ApplicationArea = All;
                Caption = 'Web Order Lines';
                Image = Links;
                RunObject = page "PC Consol. Web Order Links";
                RunPageLink = "Header Entry No." = field("Entry No.");
            }
            action(MatchedSalesOrder)
            {
                ApplicationArea = All;
                Caption = 'Matched Sales Order';
                Image = Document;
                RunObject = page "Sales Order";
                RunPageLink = "Document Type" = const(Order), "No." = field("Matched Sales Order No.");
            }
        }
        area(Promoted)
        {
            actionref(GroupOrders_Promoted; GroupOrders)
            {
            }
            actionref(MatchedSalesOrder_Promoted; MatchedSalesOrder)
            {
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        if Rec."Knapp Order" then begin
            G_OrderType := KnappTxt;
            G_OrderTypeStyle := 'Favorable';
        end else begin
            G_OrderType := ManualTxt;
            G_OrderTypeStyle := 'Attention';
        end;
    end;

    var
        G_OrderType: Text[20];
        G_OrderTypeStyle: Text;
        KnappTxt: Label 'Knapp';
        ManualTxt: Label 'Manual';
}
