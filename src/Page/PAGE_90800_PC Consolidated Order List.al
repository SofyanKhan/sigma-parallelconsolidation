//Parallel consolidated orders (one consolidated order = one future Sales Order) with the result of the comparison
//with the Sales Orders created by the OChannel process.
page 90800 "PC Consolidated Order List"
{
    Caption = 'Parallel Consolidated Orders';
    PageType = List;
    SourceTable = "PC Consolidated Order";
    SourceTableView = sorting("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
    CardPageId = "PC Consolidated Order Card";
    UsageCategory = Lists;
    ApplicationArea = All;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    RefreshOnActivate = true;

    layout
    {
        area(Content)
        {
            repeater(Group)
            {
                field("Entry No."; Rec."Entry No.")
                {
                    ApplicationArea = All;
                }
                field(OrderType; G_OrderType)
                {
                    ApplicationArea = All;
                    Caption = 'Order Type';
                    ToolTip = 'Specifies if this consolidated order is a Knapp or a Manual order.';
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
                    ToolTip = 'Specifies the departure time of the shipping agent service (route). The Process Web Orders jobs filter on it.';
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
                field("Compare Result"; Rec."Compare Result")
                {
                    ApplicationArea = All;
                    StyleExpr = G_CompareStyle;
                }
                field("Matched Sales Order No."; Rec."Matched Sales Order No.")
                {
                    ApplicationArea = All;
                }
                field("Total SO Quantity"; Rec."Total SO Quantity")
                {
                    ApplicationArea = All;
                }
                field("Compare Remark"; Rec."Compare Remark")
                {
                    ApplicationArea = All;
                }
            }
        }
        area(FactBoxes)
        {
            part(Summary; "PC Consolidation Summary")
            {
                ApplicationArea = All;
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
                ToolTip = 'Shows all Knapp and Manual consolidated orders of the same customer and route.';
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
                ToolTip = 'Opens the sales order with exactly the same items and quantities.';
                RunObject = page "Sales Order";
                RunPageLink = "Document Type" = const(Order), "No." = field("Matched Sales Order No.");
            }
        }
        area(Processing)
        {
            action(ConsolidateNow)
            {
                ApplicationArea = All;
                Caption = 'Consolidate Now';
                Image = Recalculate;
                ToolTip = 'Compares the groups whose sales orders are created and consolidates the accepted web orders which are not consolidated yet. Do not use while a Process Web Orders job is running.';

                trigger OnAction()
                var
                    L_PCCompareMgt: Codeunit "PC Compare Mgt";
                    L_PCConsolidationJob: Codeunit "PC Consolidation Job";
                begin
                    L_PCCompareMgt.CompareProcessedGroups();
                    L_PCConsolidationJob.ConsolidateWebOrders();
                    CurrPage.Update(false);
                end;
            }
            action(CompareNow)
            {
                ApplicationArea = All;
                Caption = 'Compare with Sales Orders';
                Image = CompareCOA;
                ToolTip = 'Compares the open groups whose sales orders are created by the OChannel process with those sales orders. Do not use while a Process Web Orders job is running.';

                trigger OnAction()
                var
                    L_PCCompareMgt: Codeunit "PC Compare Mgt";
                begin
                    L_PCCompareMgt.CompareProcessedGroups();
                    CurrPage.Update(false);
                end;
            }
            action(CleanUp)
            {
                ApplicationArea = All;
                Caption = 'Clean Up';
                Image = ClearLog;
                ToolTip = 'Deletes the compared consolidated orders and removes the web orders which are rejected, moved to handled or deleted. Same as the end of day CLEANUP job.';

                trigger OnAction()
                var
                    L_PCConsolidationMgt: Codeunit "PC Consolidation Mgt";
                begin
                    if not Confirm(CleanUpQst, false) then
                        exit;
                    L_PCConsolidationMgt.DeleteComparedOrders();
                    L_PCConsolidationMgt.RemoveClosedWebOrders();
                    CurrPage.Update(false);
                end;
            }
            action(Rebuild)
            {
                ApplicationArea = All;
                Caption = 'Rebuild';
                Image = Restore;
                ToolTip = 'Deletes all parallel consolidation data. The open web orders are consolidated again by the next run of the job.';

                trigger OnAction()
                var
                    L_PCConsolidationMgt: Codeunit "PC Consolidation Mgt";
                begin
                    if not Confirm(RebuildQst, false) then
                        exit;
                    L_PCConsolidationMgt.Rebuild();
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(ConsolidateNow_Promoted; ConsolidateNow)
            {
            }
            actionref(CompareNow_Promoted; CompareNow)
            {
            }
            actionref(GroupOrders_Promoted; GroupOrders)
            {
            }
        }
    }

    views
    {
        view(OpenOrders)
        {
            Caption = 'Open';
            Filters = where(Status = const(Open));
        }
        view(OpenKnapp)
        {
            Caption = 'Open Knapp Orders';
            Filters = where(Status = const(Open), "Knapp Order" = const(true));
        }
        view(OpenManual)
        {
            Caption = 'Open Manual Orders';
            Filters = where(Status = const(Open), "Knapp Order" = const(false));
        }
        view(ComparedMatch)
        {
            Caption = 'Compared - Match';
            Filters = where(Status = const(Compared), "Compare Result" = const(Match));
        }
        view(ComparedDifferent)
        {
            Caption = 'Compared - Different';
            Filters = where(Status = const(Compared), "Compare Result" = filter(Different | "No Sales Order"));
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
        case Rec."Compare Result" of
            Rec."Compare Result"::Match:
                G_CompareStyle := 'Favorable';
            Rec."Compare Result"::Different, Rec."Compare Result"::"No Sales Order":
                G_CompareStyle := 'Unfavorable';
            else
                G_CompareStyle := 'Standard';
        end;
    end;

    var
        G_OrderType: Text[20];
        G_OrderTypeStyle: Text;
        G_CompareStyle: Text;
        KnappTxt: Label 'Knapp';
        ManualTxt: Label 'Manual';
        RebuildQst: Label 'All parallel consolidation data (also the comparison results) will be deleted and built again from the open web orders. Do you want to continue?';
        CleanUpQst: Label 'The compared consolidated orders (with their comparison results) will be deleted. Do you want to continue?';
}
