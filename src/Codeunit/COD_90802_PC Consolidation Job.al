//Job Queue codeunit of the parallel consolidation. Put it in Job Queue Category SALESORDER (same as the OChannel
//Process Web Orders jobs) so it never runs while the OChannel process is creating Sales Orders.
//Parameter String:
//  blank   = compare the groups whose Sales Orders are created, then consolidate the new accepted web orders (run every 5 minutes)
//  COMPARE = only compare the groups whose Sales Orders are created (run after the Process Web Orders jobs)
//  CLEANUP = compare, then delete the compared consolidated orders and remove rejected / handled / deleted web orders (end of day)
//  CONSOLIDATE = only consolidate the new accepted web orders (no compare)
//Testing only: add ASOF=yyyy-mm-dd (separated by ;) to check the release cut-off as if that date was today, e.g.
//  CONSOLIDATE;ASOF=2026-11-26 = consolidate the web orders as at the end of 26 Nov (created after the cut-off on 26 Nov
//  or on a later day are not consolidated). Never use ASOF on the live job.
//Only reads the OChannel tables, writes only into the parallel consolidation tables. Not a SingleInstance codeunit.
codeunit 90802 "PC Consolidation Job"
{
    TableNo = "Job Queue Entry";

    trigger OnRun()
    var
        L_PCCompareMgt: Codeunit "PC Compare Mgt";
        L_PCConsolidationMgt: Codeunit "PC Consolidation Mgt";
        L_Mode: Text;
        L_AsOfDate: Date;
    begin
        ParseParameterString(Rec."Parameter String", L_Mode, L_AsOfDate);
        case L_Mode of
            CompareParameterTxt:
                L_PCCompareMgt.CompareProcessedGroups();
            CleanUpParameterTxt:
                begin
                    L_PCCompareMgt.CompareProcessedGroups();
                    L_PCConsolidationMgt.DeleteComparedOrders();
                    L_PCConsolidationMgt.RemoveClosedWebOrders();
                end;
            ConsolidateParameterTxt:
                ConsolidateWebOrders(L_AsOfDate);
            else begin
                L_PCCompareMgt.CompareProcessedGroups();
                ConsolidateWebOrders(L_AsOfDate);
            end;
        end;
    end;

    var
        CompareParameterTxt: Label 'COMPARE', Locked = true;
        CleanUpParameterTxt: Label 'CLEANUP', Locked = true;
        ConsolidateParameterTxt: Label 'CONSOLIDATE', Locked = true;
        AsOfParameterTxt: Label 'ASOF=', Locked = true;
        InvalidAsOfDateErr: Label 'The ASOF date %1 in the Parameter String is not valid. Use the format yyyy-mm-dd, e.g. ASOF=2026-11-26.', Comment = '%1 = date text';

    //Parameter String: mode (blank / COMPARE / CLEANUP / CONSOLIDATE) and optional ASOF=yyyy-mm-dd, separated by ;
    local procedure ParseParameterString(_ParameterString: Text; var _Mode: Text; var _AsOfDate: Date)
    var
        L_Part: Text;
        L_DateText: Text;
    begin
        _Mode := '';
        _AsOfDate := 0D;
        foreach L_Part in UpperCase(_ParameterString).Split(';') do begin
            L_Part := L_Part.Trim();
            if L_Part.StartsWith(AsOfParameterTxt) then begin
                L_DateText := CopyStr(L_Part, StrLen(AsOfParameterTxt) + 1).Trim();
                if not Evaluate(_AsOfDate, L_DateText, 9) then
                    Error(InvalidAsOfDateErr, L_DateText);
            end else
                if L_Part <> '' then
                    _Mode := L_Part;
        end;
    end;

    procedure ConsolidateWebOrders()
    begin
        ConsolidateWebOrders(0D);
    end;

    //Same web orders as OChannel Report 90000 "Process Web Orders" would process. Orders created in the last
    //2 minutes are skipped (the channel API can still be inserting their lines).
    //Web orders created today after the "PC Release Cut-off Time" of their Shipping Agent are skipped, they are
    //consolidated from the next day on. _AsOfDate (testing only, 0D = today): the day the cut-off is checked for.
    procedure ConsolidateWebOrders(_AsOfDate: Date)
    var
        L_TradePartner: Record "Trade Partner";
        L_InterimSH: Record "Interim Sales Header";
        L_PCConsolidationMgt: Codeunit "PC Consolidation Mgt";
        L_CutOffDateTime: DateTime;
    begin
        L_CutOffDateTime := CurrentDateTime() - (2 * 60 * 1000);
        L_PCConsolidationMgt.SetCutoffReferenceDate(_AsOfDate);

        L_TradePartner.SetLoadFields(Code, "Process Order Type", "Tracking No Valid. Required", SyncOrder);
        L_TradePartner.SetRange(SyncOrder, true);
        L_TradePartner.SetFilter("Process Order Type", '%1|%2', L_TradePartner."Process Order Type"::"Single Order", L_TradePartner."Process Order Type"::"Consolidate Order");
        if L_TradePartner.FindSet() then
            repeat
                L_InterimSH.Reset();
                L_InterimSH.SetLoadFields("Document Type", "No.", "Trade Partner Code", "Sell-to Customer No.", "Ship-to Code", "Location Code",
                    "Shipping Agent Code", "Shipping Agent Service Code", "Shipment Date", "Order Date", Special, SystemCreatedAt);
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
                        //Created today after the PC Release Cut-off Time of the Shipping Agent: consolidated from the next day on
                        if (not L_PCConsolidationMgt.IsAfterReleaseCutoff(L_InterimSH)) and
                           (not L_PCConsolidationMgt.IsWebOrderConsolidated(L_InterimSH."No."))
                        then begin
                            Commit();
                            if L_PCConsolidationMgt.Run(L_InterimSH) then
                                Commit();
                        end;
                    until L_InterimSH.Next() = 0;
            until L_TradePartner.Next() = 0;
    end;
}
