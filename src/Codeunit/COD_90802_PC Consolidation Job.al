//Job Queue codeunit of the parallel consolidation. Put it in Job Queue Category SALESORDER (same as the OChannel
//Process Web Orders jobs) so it never runs while the OChannel process is creating Sales Orders.
//Parameter String:
//  blank   = compare the groups whose Sales Orders are created, then consolidate the new accepted web orders (run every 5 minutes)
//  COMPARE = only compare the groups whose Sales Orders are created (run after the Process Web Orders jobs)
//  CLEANUP = compare, then delete the compared consolidated orders and remove rejected / handled / deleted web orders (end of day)
//Only reads the OChannel tables, writes only into the parallel consolidation tables. Not a SingleInstance codeunit.
codeunit 90802 "PC Consolidation Job"
{
    TableNo = "Job Queue Entry";

    trigger OnRun()
    var
        L_PCCompareMgt: Codeunit "PC Compare Mgt";
        L_PCConsolidationMgt: Codeunit "PC Consolidation Mgt";
    begin
        case UpperCase(Rec."Parameter String") of
            CompareParameterTxt:
                L_PCCompareMgt.CompareProcessedGroups();
            CleanUpParameterTxt:
                begin
                    L_PCCompareMgt.CompareProcessedGroups();
                    L_PCConsolidationMgt.DeleteComparedOrders();
                    L_PCConsolidationMgt.RemoveClosedWebOrders();
                end;
            else begin
                L_PCCompareMgt.CompareProcessedGroups();
                ConsolidateWebOrders();
            end;
        end;
    end;

    var
        CompareParameterTxt: Label 'COMPARE', Locked = true;
        CleanUpParameterTxt: Label 'CLEANUP', Locked = true;

    //Same web orders as OChannel Report 90000 "Process Web Orders" would process. Orders created in the last
    //2 minutes are skipped (the channel API can still be inserting their lines).
    procedure ConsolidateWebOrders()
    var
        L_TradePartner: Record "Trade Partner";
        L_InterimSH: Record "Interim Sales Header";
        L_PCConsolidationMgt: Codeunit "PC Consolidation Mgt";
        L_CutOffDateTime: DateTime;
    begin
        L_CutOffDateTime := CurrentDateTime() - (2 * 60 * 1000);

        L_TradePartner.SetLoadFields(Code, "Process Order Type", "Tracking No Valid. Required", SyncOrder);
        L_TradePartner.SetRange(SyncOrder, true);
        L_TradePartner.SetFilter("Process Order Type", '%1|%2', L_TradePartner."Process Order Type"::"Single Order", L_TradePartner."Process Order Type"::"Consolidate Order");
        if L_TradePartner.FindSet() then
            repeat
                L_InterimSH.Reset();
                L_InterimSH.SetLoadFields("Document Type", "No.", "Trade Partner Code", "Sell-to Customer No.", "Ship-to Code", "Location Code",
                    "Shipping Agent Code", "Shipping Agent Service Code", "Shipment Date", "Order Date", Special);
                L_InterimSH.SetRange("Document Type", L_InterimSH."Document Type"::Order);
                L_InterimSH.SetRange("Trade Partner Code", L_TradePartner.Code);
                L_InterimSH.SetRange(status, L_InterimSH.status::Accepted);
                L_InterimSH.SetRange("Sales Order Created", false);
                L_InterimSH.SetFilter(SystemCreatedAt, '<%1', L_CutOffDateTime);
                if L_TradePartner.Code = 'LIFERAY' then
                    L_InterimSH.SetRange("Consolidated Order", true);
                if L_TradePartner."Tracking No Valid. Required" then
                    L_InterimSH.SetFilter("Tracking No.", '<>%1', '');
                if L_InterimSH.FindSet() then
                    repeat
                        if not L_PCConsolidationMgt.IsWebOrderConsolidated(L_InterimSH."No.") then begin
                            Commit();
                            if L_PCConsolidationMgt.Run(L_InterimSH) then
                                Commit();
                        end;
                    until L_InterimSH.Next() = 0;
            until L_TradePartner.Next() = 0;
    end;
}
