//FactBox on the Parallel Consolidated Orders list: open Knapp / Manual orders and comparison results
page 90803 "PC Consolidation Summary"
{
    Caption = 'Parallel Consolidation Summary';
    PageType = CardPart;
    SourceTable = "PC Consolidated Order";
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(Open)
            {
                Caption = 'Open (waiting for Sales Orders)';
                field(OpenOrders; G_OpenOrders)
                {
                    ApplicationArea = All;
                    Caption = 'Total Orders';
                }
                field(OpenKnapp; G_OpenKnapp)
                {
                    ApplicationArea = All;
                    Caption = 'Knapp Orders';
                    Style = Favorable;
                    StyleExpr = true;
                }
                field(OpenManual; G_OpenManual)
                {
                    ApplicationArea = All;
                    Caption = 'Manual Orders';
                    Style = Attention;
                    StyleExpr = true;
                }
            }
            group(Compared)
            {
                Caption = 'Compared with Sales Orders';
                field(ComparedOrders; G_ComparedOrders)
                {
                    ApplicationArea = All;
                    Caption = 'Compared Orders';
                }
                field(MatchOrders; G_MatchOrders)
                {
                    ApplicationArea = All;
                    Caption = 'Match';
                    Style = Favorable;
                    StyleExpr = true;
                }
                field(DifferentOrders; G_DifferentOrders)
                {
                    ApplicationArea = All;
                    Caption = 'Different / No Sales Order';
                    Style = Unfavorable;
                    StyleExpr = true;
                }
                field(MatchedSalesOrders; G_MatchedSalesOrders)
                {
                    ApplicationArea = All;
                    Caption = 'With exact Sales Order';
                    ToolTip = 'Specifies the number of compared consolidated orders with a sales order which has exactly the same items and quantities.';
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        CalcTotals();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        CalcTotals();
    end;

    local procedure CalcTotals()
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
    begin
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Open);
        G_OpenOrders := L_PCConsolidatedOrder.Count();
        L_PCConsolidatedOrder.SetRange("Knapp Order", true);
        G_OpenKnapp := L_PCConsolidatedOrder.Count();
        G_OpenManual := G_OpenOrders - G_OpenKnapp;

        L_PCConsolidatedOrder.Reset();
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Compared);
        G_ComparedOrders := L_PCConsolidatedOrder.Count();
        L_PCConsolidatedOrder.SetRange("Compare Result", L_PCConsolidatedOrder."Compare Result"::Match);
        G_MatchOrders := L_PCConsolidatedOrder.Count();
        G_DifferentOrders := G_ComparedOrders - G_MatchOrders;
        L_PCConsolidatedOrder.SetRange("Compare Result");
        L_PCConsolidatedOrder.SetFilter("Matched Sales Order No.", '<>%1', '');
        G_MatchedSalesOrders := L_PCConsolidatedOrder.Count();
    end;

    var
        G_OpenOrders: Integer;
        G_OpenKnapp: Integer;
        G_OpenManual: Integer;
        G_ComparedOrders: Integer;
        G_MatchOrders: Integer;
        G_DifferentOrders: Integer;
        G_MatchedSalesOrders: Integer;
}
