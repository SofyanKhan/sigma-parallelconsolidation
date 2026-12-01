//Adds a web order into the parallel consolidation tables (90800/90801/90802) and removes it again.
//Consolidated order = Sales Order (1:1). The split is the same as OChannel codeunit 90066 "Create Consolidate SO":
//  group (Customer, Ship-to, Location, Shipping Agent, Service; no Trade Partner; Single Order: one group per web order)
//  -> Manual / Knapp (Knapp customer AND Knapp route AND Knapp item AND Quantity <= Knapp Threshold Quantity)
//  -> Changed UnitPrice yes / no
//  -> Knapp batches of "Knapp Consolidation Counter" lines (30 if blank)
//An item line is unique within the group (same aggregation as CreateTemporarySalesLine). When its quantity changes
//and it becomes Knapp / Manual, the line moves to the other consolidated order of the group.
//No Sales Order is created. When the OChannel process has created the Sales Orders of a group, the group is compared
//(codeunit "PC Compare Mgt") and closed, new web orders of the same customer / route start a new group.
//Only writes into the parallel consolidation tables, never into OChannel tables or Sales Header / Line.
//Not a SingleInstance codeunit.
codeunit 90800 "PC Consolidation Mgt"
{
    TableNo = "Interim Sales Header";

    trigger OnRun()
    begin
        AddWebOrder(Rec);
    end;

    var
        G_KnappBatchSize: Integer;
        G_ReleaseCutoffTimes: Dictionary of [Code[10], Time];
        G_CutoffReferenceDate: Date;

    procedure AddWebOrder(_InterimSH: Record "Interim Sales Header")
    var
        L_TradePartner: Record "Trade Partner";
    begin
        if IsWebOrderConsolidated(_InterimSH."No.") then
            exit;

        L_TradePartner.SetLoadFields(Code, "Process Order Type");
        L_TradePartner.Get(_InterimSH."Trade Partner Code");
        case L_TradePartner."Process Order Type" of
            L_TradePartner."Process Order Type"::"Single Order":
                AddOrder(_InterimSH, true);
            L_TradePartner."Process Order Type"::"Consolidate Order":
                AddOrder(_InterimSH, false);
        end;
    end;

    procedure IsWebOrderConsolidated(_WebOrderNo: Code[250]): Boolean
    var
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
    begin
        L_PCConsolWebOrderLink.SetRange("Web Order No.", _WebOrderNo);
        exit(not L_PCConsolWebOrderLink.IsEmpty);
    end;

    #Region Release cut-off
    //True when the web order was created today after the "PC Release Cut-off Time" of its Shipping Agent.
    //Such a web order is not consolidated today, it is consolidated from the next day on.
    //No Shipping Agent or blank cut-off time = no cut-off. Date and time are in the time zone of the session.
    procedure IsAfterReleaseCutoff(_InterimSH: Record "Interim Sales Header"): Boolean
    var
        L_CutoffTime: Time;
        L_Today: Date;
        L_CreatedDate: Date;
    begin
        if _InterimSH.SystemCreatedAt = 0DT then
            exit(false);
        L_Today := GetCutoffReferenceDate();
        L_CreatedDate := DT2Date(_InterimSH.SystemCreatedAt);
        //Test date (ASOF): web orders created after that day did not exist yet on that day
        if L_CreatedDate > L_Today then
            exit(true);
        //Created on an earlier day: consolidate it now
        if L_CreatedDate < L_Today then
            exit(false);
        L_CutoffTime := GetReleaseCutoffTime(_InterimSH."Shipping Agent Code");
        if L_CutoffTime = 0T then
            exit(false);
        exit(DT2Time(_InterimSH.SystemCreatedAt) > L_CutoffTime);
    end;

    //Testing only (Parameter String ASOF=yyyy-mm-dd of the PC Consolidation Job): the cut-off is checked as if this date
    //was today, so a past day of a restored environment can be replayed. 0D = Today (normal use).
    procedure SetCutoffReferenceDate(_ReferenceDate: Date)
    begin
        G_CutoffReferenceDate := _ReferenceDate;
    end;

    procedure GetCutoffReferenceDate(): Date
    begin
        if G_CutoffReferenceDate <> 0D then
            exit(G_CutoffReferenceDate);
        exit(Today());
    end;

    procedure GetReleaseCutoffTime(_ShippingAgentCode: Code[10]): Time
    var
        L_ShippingAgent: Record "Shipping Agent";
        L_CutoffTime: Time;
    begin
        if _ShippingAgentCode = '' then
            exit(0T);
        if G_ReleaseCutoffTimes.Get(_ShippingAgentCode, L_CutoffTime) then
            exit(L_CutoffTime);
        L_ShippingAgent.SetLoadFields("PC Release Cut-off Time");
        if L_ShippingAgent.Get(_ShippingAgentCode) then
            L_CutoffTime := L_ShippingAgent."PC Release Cut-off Time";
        G_ReleaseCutoffTimes.Add(_ShippingAgentCode, L_CutoffTime);
        exit(L_CutoffTime);
    end;
    #EndRegion Release cut-off

    #Region Add web order
    //Consolidate Order: same aggregation as CreateTemporaryOrder / CreateTemporarySalesLine of OChannel codeunit 90066.
    //Single Order: one group per web order, no aggregation, Changed UnitPrice always true (SingleOrder_CreateTemporarySalesLine).
    local procedure AddOrder(_InterimSH: Record "Interim Sales Header"; _SingleOrder: Boolean)
    var
        L_InterimSL: Record "Interim Sales Line";
        L_TemplateOrder: Record "PC Consolidated Order";
        L_TargetOrder: Record "PC Consolidated Order";
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_GroupEntryNo: Integer;
        L_KnappLine: Boolean;
        L_ChangedUnitPrice: Boolean;
    begin
        if not FindInterimLines(_InterimSH, L_InterimSL) then
            exit;

        //Group of the web order (0 = group does not exist yet)
        if _SingleOrder then
            L_GroupEntryNo := 0
        else
            L_GroupEntryNo := FindGroup(_InterimSH);
        InitTemplateOrder(_InterimSH, _SingleOrder, L_GroupEntryNo, L_TemplateOrder);

        repeat
            if (not _SingleOrder) and (L_GroupEntryNo <> 0) and FindGroupLine(L_GroupEntryNo, L_InterimSL, L_PCConsolidatedOrderLine) then begin
                //Same item / price already in the group: add the quantity, Knapp / Manual on the new total quantity
                L_PCConsolidatedOrderLine.Quantity := L_PCConsolidatedOrderLine.Quantity + L_InterimSL."Qty. to Deliver";
                L_PCConsolidatedOrderLine.Modify();
                L_KnappLine := CalcKnappLine(L_TemplateOrder."Knapp Customer", L_TemplateOrder."Knapp Route", L_PCConsolidatedOrderLine."Item No.", L_PCConsolidatedOrderLine.Quantity);
                if L_KnappLine <> L_PCConsolidatedOrderLine."Knapp Line" then
                    MoveLineToOtherType(L_PCConsolidatedOrderLine, L_KnappLine)
                else
                    TouchOrder(L_PCConsolidatedOrderLine."Header Entry No.");
            end else begin
                if _SingleOrder then
                    L_ChangedUnitPrice := true
                else
                    L_ChangedUnitPrice := L_InterimSL."Changed UnitPrice";
                L_KnappLine := CalcKnappLine(L_TemplateOrder."Knapp Customer", L_TemplateOrder."Knapp Route", L_InterimSL."No.", L_InterimSL."Qty. to Deliver");
                GetTargetOrder(L_TemplateOrder, L_GroupEntryNo, L_KnappLine, L_ChangedUnitPrice, L_TargetOrder);
                InsertLine(L_TargetOrder, _InterimSH, L_InterimSL, L_ChangedUnitPrice, _SingleOrder, L_PCConsolidatedOrderLine);
            end;

            InsertWebOrderLink(_InterimSH, L_InterimSL, L_PCConsolidatedOrderLine);
        until L_InterimSL.Next() = 0;
    end;

    //Open group of the web order. A group whose Sales Orders are already created by the OChannel process is compared and closed first,
    //so the new web order starts a new group (same as the OChannel process which creates a new Sales Order for it).
    local procedure FindGroup(_InterimSH: Record "Interim Sales Header"): Integer
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_PCCompareMgt: Codeunit "PC Compare Mgt";
    begin
        L_PCConsolidatedOrder.SetLoadFields("Group Entry No.");
        //No Trade Partner filter: same as CreateTemporarySalesLine of codeunit 90066, web orders of different trade partners go into the same Sales Order
        L_PCConsolidatedOrder.SetCurrentKey("Sell-to Customer No.", "Ship-to Code", "Location Code", "Shipping Agent Code", "Shipping Agent Service Code");
        L_PCConsolidatedOrder.SetRange("Sell-to Customer No.", _InterimSH."Sell-to Customer No.");
        L_PCConsolidatedOrder.SetRange("Process Order Type", L_PCConsolidatedOrder."Process Order Type"::"Consolidate Order");
        L_PCConsolidatedOrder.SetRange("Ship-to Code", _InterimSH."Ship-to Code");
        L_PCConsolidatedOrder.SetRange("Location Code", _InterimSH."Location Code");
        L_PCConsolidatedOrder.SetRange("Shipping Agent Code", _InterimSH."Shipping Agent Code");
        L_PCConsolidatedOrder.SetRange("Shipping Agent Service Code", _InterimSH."Shipping Agent Service Code");
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Open);
        if not L_PCConsolidatedOrder.FindFirst() then
            exit(0);

        if L_PCCompareMgt.GroupHasSalesOrder(L_PCConsolidatedOrder."Group Entry No.") then begin
            L_PCCompareMgt.CompareGroup(L_PCConsolidatedOrder."Group Entry No.");
            exit(0);
        end;
        exit(L_PCConsolidatedOrder."Group Entry No.");
    end;

    local procedure FindGroupLine(_GroupEntryNo: Integer; _InterimSL: Record "Interim Sales Line"; var _PCConsolidatedOrderLine: Record "PC Consolidated Order Line"): Boolean
    begin
        _PCConsolidatedOrderLine.Reset();
        _PCConsolidatedOrderLine.SetCurrentKey("Group Entry No.", "Item No.", "Changed UnitPrice", "Unit Price");
        _PCConsolidatedOrderLine.SetRange("Group Entry No.", _GroupEntryNo);
        _PCConsolidatedOrderLine.SetRange(Closed, false);
        _PCConsolidatedOrderLine.SetRange("Item No.", _InterimSL."No.");
        _PCConsolidatedOrderLine.SetRange("Changed UnitPrice", _InterimSL."Changed UnitPrice");
        if _InterimSL."Changed UnitPrice" = true then
            _PCConsolidatedOrderLine.SetRange("Unit Price", _InterimSL."Unit Price");
        exit(_PCConsolidatedOrderLine.FindFirst());
    end;

    //Group fields (not inserted). Knapp Customer / Route are taken from the existing group to keep the group consistent
    local procedure InitTemplateOrder(_InterimSH: Record "Interim Sales Header"; _SingleOrder: Boolean; _GroupEntryNo: Integer; var _TemplateOrder: Record "PC Consolidated Order")
    var
        L_GroupOrder: Record "PC Consolidated Order";
    begin
        _TemplateOrder.Init();
        if _SingleOrder then begin
            _TemplateOrder."Process Order Type" := _TemplateOrder."Process Order Type"::"Single Order";
            _TemplateOrder."Web Order No." := _InterimSH."No.";
        end else
            _TemplateOrder."Process Order Type" := _TemplateOrder."Process Order Type"::"Consolidate Order";
        _TemplateOrder."Trade Partner Code" := _InterimSH."Trade Partner Code";
        _TemplateOrder."Sell-to Customer No." := _InterimSH."Sell-to Customer No.";
        _TemplateOrder."Ship-to Code" := _InterimSH."Ship-to Code";
        _TemplateOrder."Location Code" := _InterimSH."Location Code";
        _TemplateOrder."Shipping Agent Code" := _InterimSH."Shipping Agent Code";
        _TemplateOrder."Shipping Agent Service Code" := _InterimSH."Shipping Agent Service Code";
        _TemplateOrder."Group Entry No." := _GroupEntryNo;

        if (_GroupEntryNo <> 0) and FindAnyGroupOrder(_GroupEntryNo, L_GroupOrder) then begin
            _TemplateOrder."Knapp Customer" := L_GroupOrder."Knapp Customer";
            _TemplateOrder."Knapp Route" := L_GroupOrder."Knapp Route";
        end else begin
            _TemplateOrder."Knapp Customer" := IsKnappCustomer(_InterimSH."Sell-to Customer No.");
            _TemplateOrder."Knapp Route" := IsKnappRoute(_InterimSH."Shipping Agent Code", _InterimSH."Shipping Agent Service Code");
        end;
    end;

    //Manual: the one Manual order of the group (per Changed UnitPrice).
    //Knapp: the first Knapp batch (per Changed UnitPrice) which has room, otherwise a new batch
    local procedure GetTargetOrder(_TemplateOrder: Record "PC Consolidated Order"; var _GroupEntryNo: Integer; _KnappOrder: Boolean; _ChangedUnitPrice: Boolean; var _TargetOrder: Record "PC Consolidated Order")
    var
        L_NextBatchNo: Integer;
    begin
        L_NextBatchNo := 1;
        if _GroupEntryNo <> 0 then begin
            _TargetOrder.Reset();
            _TargetOrder.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
            _TargetOrder.SetRange("Group Entry No.", _GroupEntryNo);
            _TargetOrder.SetRange(Status, _TargetOrder.Status::Open);
            _TargetOrder.SetRange("Knapp Order", _KnappOrder);
            _TargetOrder.SetRange("Changed UnitPrice", _ChangedUnitPrice);
            if not _KnappOrder then begin
                if _TargetOrder.FindFirst() then
                    exit;
            end else begin
                _TargetOrder.SetFilter("Line Count", '<%1', GetKnappBatchSize());
                if _TargetOrder.FindFirst() then
                    exit;
                _TargetOrder.SetRange("Line Count");
                if _TargetOrder.FindLast() then
                    L_NextBatchNo := _TargetOrder."Batch No." + 1;
            end;
        end;

        //New consolidated order
        _TargetOrder := _TemplateOrder;
        _TargetOrder."Entry No." := 0;
        _TargetOrder."Group Entry No." := _GroupEntryNo;
        _TargetOrder."Knapp Order" := _KnappOrder;
        _TargetOrder."Changed UnitPrice" := _ChangedUnitPrice;
        if _KnappOrder then
            _TargetOrder."Batch No." := L_NextBatchNo
        else
            _TargetOrder."Batch No." := 0;
        _TargetOrder."Line Count" := 0;
        _TargetOrder.Status := _TargetOrder.Status::Open;
        _TargetOrder."Created At" := CurrentDateTime();
        _TargetOrder."Last Updated At" := _TargetOrder."Created At";
        _TargetOrder.Insert();

        //First order of a new group: the group gets the Entry No. of its first order
        if _GroupEntryNo = 0 then begin
            _GroupEntryNo := _TargetOrder."Entry No.";
            _TargetOrder."Group Entry No." := _GroupEntryNo;
            _TargetOrder.Modify();
        end;
    end;

    local procedure InsertLine(var _PCConsolidatedOrder: Record "PC Consolidated Order"; _InterimSH: Record "Interim Sales Header"; _InterimSL: Record "Interim Sales Line"; _ChangedUnitPrice: Boolean; _SingleOrder: Boolean; var _PCConsolidatedOrderLine: Record "PC Consolidated Order Line")
    begin
        _PCConsolidatedOrderLine.Init();
        _PCConsolidatedOrderLine."Header Entry No." := _PCConsolidatedOrder."Entry No.";
        _PCConsolidatedOrderLine."Line No." := GetNextLineNo(_PCConsolidatedOrder."Entry No.");
        _PCConsolidatedOrderLine."Group Entry No." := _PCConsolidatedOrder."Group Entry No.";
        _PCConsolidatedOrderLine."Item No." := _InterimSL."No.";
        _PCConsolidatedOrderLine.Quantity := _InterimSL."Qty. to Deliver";
        _PCConsolidatedOrderLine."Changed UnitPrice" := _ChangedUnitPrice;
        if _SingleOrder or _InterimSL."Changed UnitPrice" then
            _PCConsolidatedOrderLine."Unit Price" := _InterimSL."Unit Price";
        _PCConsolidatedOrderLine."Unit Volume" := _InterimSL."Unit Volume";
        _PCConsolidatedOrderLine."Special Order" := _InterimSH.Special;
        _PCConsolidatedOrderLine."Shipment Date" := _InterimSH."Shipment Date";
        _PCConsolidatedOrderLine."Order Date" := _InterimSH."Order Date";
        _PCConsolidatedOrderLine."First Web Order No." := _InterimSH."No.";
        _PCConsolidatedOrderLine."Knapp Line" := _PCConsolidatedOrder."Knapp Order";
        _PCConsolidatedOrderLine.Insert();

        _PCConsolidatedOrder."Line Count" += 1;
        _PCConsolidatedOrder."Last Updated At" := CurrentDateTime();
        _PCConsolidatedOrder.Modify();
    end;

    local procedure FindInterimLines(_InterimSH: Record "Interim Sales Header"; var _InterimSL: Record "Interim Sales Line"): Boolean
    begin
        //Same filter as OChannel codeunit 90066
        _InterimSL.Reset();
        _InterimSL.SetLoadFields("Document Type", "Document No", "Line No.", "No.", "Qty. to Deliver", "Unit Price", "Changed UnitPrice", "Unit Volume", "Reason Code");
        _InterimSL.SetRange("Document Type", _InterimSH."Document Type");
        _InterimSL.SetRange("Document No", _InterimSH."No.");
        _InterimSL.SetFilter("Reason Code", '%1|%2', 'Order line created', 'Partial Quantity Delivered');
        _InterimSL.SetFilter("Qty. to Deliver", '>%1', 0);
        exit(_InterimSL.FindSet());
    end;

    local procedure InsertWebOrderLink(_InterimSH: Record "Interim Sales Header"; _InterimSL: Record "Interim Sales Line"; _PCConsolidatedOrderLine: Record "PC Consolidated Order Line")
    var
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
    begin
        L_PCConsolWebOrderLink.Init();
        L_PCConsolWebOrderLink."Web Order No." := _InterimSH."No.";
        L_PCConsolWebOrderLink."Web Order Line No." := _InterimSL."Line No.";
        L_PCConsolWebOrderLink."Header Entry No." := _PCConsolidatedOrderLine."Header Entry No.";
        L_PCConsolWebOrderLink."Line No." := _PCConsolidatedOrderLine."Line No.";
        L_PCConsolWebOrderLink."Item No." := _InterimSL."No.";
        L_PCConsolWebOrderLink.Quantity := _InterimSL."Qty. to Deliver";
        L_PCConsolWebOrderLink."Trade Partner Code" := _InterimSH."Trade Partner Code";
        L_PCConsolWebOrderLink."Created At" := CurrentDateTime();
        L_PCConsolWebOrderLink."Web Order Created At" := _InterimSH.SystemCreatedAt;
        L_PCConsolWebOrderLink.Insert();
    end;
    #EndRegion Add web order

    #Region Move lines between the consolidated orders of a group
    //The line becomes Knapp / Manual: move it to the Knapp batch with room / the Manual order of the group
    local procedure MoveLineToOtherType(var _PCConsolidatedOrderLine: Record "PC Consolidated Order Line"; _KnappOrder: Boolean)
    var
        L_SourceOrder: Record "PC Consolidated Order";
        L_TargetOrder: Record "PC Consolidated Order";
        L_GroupEntryNo: Integer;
    begin
        if not L_SourceOrder.Get(_PCConsolidatedOrderLine."Header Entry No.") then
            exit;
        L_GroupEntryNo := L_SourceOrder."Group Entry No.";
        GetTargetOrder(L_SourceOrder, L_GroupEntryNo, _KnappOrder, L_SourceOrder."Changed UnitPrice", L_TargetOrder);
        MoveLineToOrder(_PCConsolidatedOrderLine, L_TargetOrder);
    end;

    //Moves the line (and its web order links) to another consolidated order of the same group
    local procedure MoveLineToOrder(var _PCConsolidatedOrderLine: Record "PC Consolidated Order Line"; var _TargetOrder: Record "PC Consolidated Order")
    var
        L_SourceOrder: Record "PC Consolidated Order";
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
        L_ModifyWebOrderLink: Record "PC Consol. Web Order Link";
        L_LinkWebOrderNos: List of [Code[250]];
        L_LinkWebOrderLineNos: List of [Integer];
        L_OldHeaderEntryNo: Integer;
        L_OldLineNo: Integer;
        L_NewLineNo: Integer;
        i: Integer;
    begin
        L_OldHeaderEntryNo := _PCConsolidatedOrderLine."Header Entry No.";
        L_OldLineNo := _PCConsolidatedOrderLine."Line No.";
        if L_OldHeaderEntryNo = _TargetOrder."Entry No." then
            exit;
        L_NewLineNo := GetNextLineNo(_TargetOrder."Entry No.");

        _PCConsolidatedOrderLine."Knapp Line" := _TargetOrder."Knapp Order";
        _PCConsolidatedOrderLine.Modify();
        _PCConsolidatedOrderLine.Rename(_TargetOrder."Entry No.", L_NewLineNo);

        L_PCConsolWebOrderLink.SetLoadFields("Web Order No.", "Web Order Line No.");
        L_PCConsolWebOrderLink.SetCurrentKey("Header Entry No.", "Line No.");
        L_PCConsolWebOrderLink.SetRange("Header Entry No.", L_OldHeaderEntryNo);
        L_PCConsolWebOrderLink.SetRange("Line No.", L_OldLineNo);
        if L_PCConsolWebOrderLink.FindSet() then
            repeat
                L_LinkWebOrderNos.Add(L_PCConsolWebOrderLink."Web Order No.");
                L_LinkWebOrderLineNos.Add(L_PCConsolWebOrderLink."Web Order Line No.");
            until L_PCConsolWebOrderLink.Next() = 0;
        for i := 1 to L_LinkWebOrderNos.Count() do
            if L_ModifyWebOrderLink.Get(L_LinkWebOrderNos.Get(i), L_LinkWebOrderLineNos.Get(i)) then begin
                L_ModifyWebOrderLink."Header Entry No." := _TargetOrder."Entry No.";
                L_ModifyWebOrderLink."Line No." := L_NewLineNo;
                L_ModifyWebOrderLink.Modify();
            end;

        _TargetOrder."Line Count" += 1;
        _TargetOrder."Last Updated At" := CurrentDateTime();
        _TargetOrder.Modify();
        if L_SourceOrder.Get(L_OldHeaderEntryNo) then
            DecreaseLineCount(L_SourceOrder);
    end;

    local procedure DecreaseLineCount(var _PCConsolidatedOrder: Record "PC Consolidated Order")
    begin
        _PCConsolidatedOrder."Line Count" -= 1;
        if _PCConsolidatedOrder."Line Count" <= 0 then
            _PCConsolidatedOrder.Delete()
        else begin
            _PCConsolidatedOrder."Last Updated At" := CurrentDateTime();
            _PCConsolidatedOrder.Modify();
        end;
    end;

    local procedure TouchOrder(_HeaderEntryNo: Integer)
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
    begin
        if L_PCConsolidatedOrder.Get(_HeaderEntryNo) then begin
            L_PCConsolidatedOrder."Last Updated At" := CurrentDateTime();
            L_PCConsolidatedOrder.Modify();
        end;
    end;

    local procedure GetNextLineNo(_HeaderEntryNo: Integer): Integer
    var
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
    begin
        L_PCConsolidatedOrderLine.SetLoadFields("Header Entry No.", "Line No.");
        L_PCConsolidatedOrderLine.SetRange("Header Entry No.", _HeaderEntryNo);
        if L_PCConsolidatedOrderLine.FindLast() then
            exit(L_PCConsolidatedOrderLine."Line No." + 10000);
        exit(10000);
    end;

    local procedure FindAnyGroupOrder(_GroupEntryNo: Integer; var _PCConsolidatedOrder: Record "PC Consolidated Order"): Boolean
    begin
        _PCConsolidatedOrder.Reset();
        _PCConsolidatedOrder.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
        _PCConsolidatedOrder.SetRange("Group Entry No.", _GroupEntryNo);
        _PCConsolidatedOrder.SetRange(Status, _PCConsolidatedOrder.Status::Open);
        exit(_PCConsolidatedOrder.FindFirst());
    end;
    #EndRegion Move lines

    #Region Refresh (before compare)
    //Same as at the time of SO creation in OChannel:
    //1. Knapp customer / route / item threshold are checked again with the setup of this moment, lines move if needed.
    //2. Knapp batches are re-packed (lines from the last batch fill the gaps of the earlier batches).
    procedure RefreshGroup(_GroupEntryNo: Integer)
    var
        L_GroupOrder: Record "PC Consolidated Order";
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_MoveLine: Record "PC Consolidated Order Line";
        L_MoveHeaderNos: List of [Integer];
        L_MoveLineNos: List of [Integer];
        L_MoveToKnapp: List of [Boolean];
        L_KnappCustomer: Boolean;
        L_KnappRoute: Boolean;
        L_KnappLine: Boolean;
        i: Integer;
    begin
        if not FindAnyGroupOrder(_GroupEntryNo, L_GroupOrder) then
            exit;

        L_KnappCustomer := IsKnappCustomer(L_GroupOrder."Sell-to Customer No.");
        L_KnappRoute := IsKnappRoute(L_GroupOrder."Shipping Agent Code", L_GroupOrder."Shipping Agent Service Code");
        L_PCConsolidatedOrder.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
        L_PCConsolidatedOrder.SetRange("Group Entry No.", _GroupEntryNo);
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Open);
        if L_PCConsolidatedOrder.FindSet() then
            repeat
                if (L_PCConsolidatedOrder."Knapp Customer" <> L_KnappCustomer) or (L_PCConsolidatedOrder."Knapp Route" <> L_KnappRoute) then begin
                    L_PCConsolidatedOrder."Knapp Customer" := L_KnappCustomer;
                    L_PCConsolidatedOrder."Knapp Route" := L_KnappRoute;
                    L_PCConsolidatedOrder.Modify();
                end;
            until L_PCConsolidatedOrder.Next() = 0;

        L_PCConsolidatedOrderLine.SetLoadFields("Header Entry No.", "Line No.", "Item No.", Quantity, "Knapp Line");
        L_PCConsolidatedOrderLine.SetCurrentKey("Group Entry No.", "Item No.", "Changed UnitPrice", "Unit Price");
        L_PCConsolidatedOrderLine.SetRange("Group Entry No.", _GroupEntryNo);
        L_PCConsolidatedOrderLine.SetRange(Closed, false);
        if L_PCConsolidatedOrderLine.FindSet() then
            repeat
                L_KnappLine := CalcKnappLine(L_KnappCustomer, L_KnappRoute, L_PCConsolidatedOrderLine."Item No.", L_PCConsolidatedOrderLine.Quantity);
                if L_KnappLine <> L_PCConsolidatedOrderLine."Knapp Line" then begin
                    L_MoveHeaderNos.Add(L_PCConsolidatedOrderLine."Header Entry No.");
                    L_MoveLineNos.Add(L_PCConsolidatedOrderLine."Line No.");
                    L_MoveToKnapp.Add(L_KnappLine);
                end;
            until L_PCConsolidatedOrderLine.Next() = 0;
        for i := 1 to L_MoveHeaderNos.Count() do
            if L_MoveLine.Get(L_MoveHeaderNos.Get(i), L_MoveLineNos.Get(i)) then
                MoveLineToOtherType(L_MoveLine, L_MoveToKnapp.Get(i));

        RepackKnappBatches(_GroupEntryNo, false);
        RepackKnappBatches(_GroupEntryNo, true);
    end;

    //Moves lines from the last Knapp batch into the earlier batches which are not full, until only the last batch is not full
    local procedure RepackKnappBatches(_GroupEntryNo: Integer; _ChangedUnitPrice: Boolean)
    var
        L_FirstWithRoom: Record "PC Consolidated Order";
        L_LastBatch: Record "PC Consolidated Order";
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_BatchSize: Integer;
    begin
        L_BatchSize := GetKnappBatchSize();
        while true do begin
            L_FirstWithRoom.Reset();
            L_FirstWithRoom.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
            L_FirstWithRoom.SetRange("Group Entry No.", _GroupEntryNo);
            L_FirstWithRoom.SetRange(Status, L_FirstWithRoom.Status::Open);
            L_FirstWithRoom.SetRange("Knapp Order", true);
            L_FirstWithRoom.SetRange("Changed UnitPrice", _ChangedUnitPrice);
            L_LastBatch.CopyFilters(L_FirstWithRoom);
            L_LastBatch.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
            L_FirstWithRoom.SetFilter("Line Count", '<%1', L_BatchSize);
            if not L_FirstWithRoom.FindFirst() then
                exit;
            if not L_LastBatch.FindLast() then
                exit;
            if L_FirstWithRoom."Batch No." >= L_LastBatch."Batch No." then
                exit;

            L_PCConsolidatedOrderLine.Reset();
            L_PCConsolidatedOrderLine.SetRange("Header Entry No.", L_LastBatch."Entry No.");
            if not L_PCConsolidatedOrderLine.FindLast() then
                L_LastBatch.Delete()
            else
                MoveLineToOrder(L_PCConsolidatedOrderLine, L_FirstWithRoom);
        end;
    end;
    #EndRegion Refresh

    #Region Knapp / Manual (same rules as OChannel codeunit 90066 CreateTemporarySalesLine)
    //Knapp Line = Knapp customer AND Knapp route AND Knapp item AND Quantity <= Knapp Threshold Quantity
    procedure CalcKnappLine(_KnappCustomer: Boolean; _KnappRoute: Boolean; _ItemNo: Code[20]; _Quantity: Decimal): Boolean
    var
        L_Item: Record Item;
    begin
        if not (_KnappCustomer and _KnappRoute) then
            exit(false);

        L_Item.SetLoadFields("Knapp Item", "Knapp Threshold Quantity");
        if not L_Item.Get(_ItemNo) then
            exit(false);
        if not L_Item."Knapp Item" then
            exit(false);
        exit(_Quantity <= L_Item."Knapp Threshold Quantity");
    end;

    local procedure IsKnappCustomer(_CustomerNo: Code[20]): Boolean
    var
        L_Customer: Record Customer;
    begin
        L_Customer.SetLoadFields("Knapp Customer");
        if L_Customer.Get(_CustomerNo) then
            exit(L_Customer."Knapp Customer");
        exit(false);
    end;

    local procedure IsKnappRoute(_ShippingAgentCode: Code[10]; _ShippingAgentServiceCode: Code[250]): Boolean
    var
        L_ShippingAgentServices: Record "Shipping Agent Services";
    begin
        if (_ShippingAgentCode = '') or (_ShippingAgentServiceCode = '') then
            exit(false);
        L_ShippingAgentServices.SetLoadFields("Knapp Round");
        L_ShippingAgentServices.SetRange("Shipping Agent Code", _ShippingAgentCode);
        L_ShippingAgentServices.SetRange(Code, _ShippingAgentServiceCode);
        if L_ShippingAgentServices.FindFirst() then
            exit(L_ShippingAgentServices."Knapp Round");
        exit(false);
    end;

    //Same as OChannel codeunit 90066: "Knapp Consolidation Counter", 30 if blank
    procedure GetKnappBatchSize(): Integer
    var
        L_GeneralSetupChannels: Record "General Setup - Channels";
    begin
        if G_KnappBatchSize > 0 then
            exit(G_KnappBatchSize);
        L_GeneralSetupChannels.SetLoadFields("Knapp Consolidation Counter");
        if L_GeneralSetupChannels.Get() then
            G_KnappBatchSize := L_GeneralSetupChannels."Knapp Consolidation Counter";
        if G_KnappBatchSize <= 0 then
            G_KnappBatchSize := 30;
        exit(G_KnappBatchSize);
    end;
    #EndRegion Knapp / Manual

    #Region Remove / Clean up
    //Removes one web order line from the consolidation tables
    procedure RemoveWebOrderLink(_WebOrderNo: Code[250]; _WebOrderLineNo: Integer)
    var
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
        L_OtherWebOrderLink: Record "PC Consol. Web Order Link";
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_KnappLine: Boolean;
    begin
        if not L_PCConsolWebOrderLink.Get(_WebOrderNo, _WebOrderLineNo) then
            exit;
        L_PCConsolWebOrderLink.Delete();

        if not L_PCConsolidatedOrderLine.Get(L_PCConsolWebOrderLink."Header Entry No.", L_PCConsolWebOrderLink."Line No.") then
            exit;

        L_OtherWebOrderLink.SetCurrentKey("Header Entry No.", "Line No.");
        L_OtherWebOrderLink.SetRange("Header Entry No.", L_PCConsolWebOrderLink."Header Entry No.");
        L_OtherWebOrderLink.SetRange("Line No.", L_PCConsolWebOrderLink."Line No.");
        if L_OtherWebOrderLink.IsEmpty then begin
            L_PCConsolidatedOrderLine.Delete();
            if L_PCConsolidatedOrder.Get(L_PCConsolWebOrderLink."Header Entry No.") then
                DecreaseLineCount(L_PCConsolidatedOrder);
        end else begin
            L_PCConsolidatedOrderLine.Quantity := L_PCConsolidatedOrderLine.Quantity - L_PCConsolWebOrderLink.Quantity;
            L_PCConsolidatedOrderLine.Modify();
            if L_PCConsolidatedOrder.Get(L_PCConsolidatedOrderLine."Header Entry No.") then begin
                L_KnappLine := CalcKnappLine(L_PCConsolidatedOrder."Knapp Customer", L_PCConsolidatedOrder."Knapp Route", L_PCConsolidatedOrderLine."Item No.", L_PCConsolidatedOrderLine.Quantity);
                if L_KnappLine <> L_PCConsolidatedOrderLine."Knapp Line" then
                    MoveLineToOtherType(L_PCConsolidatedOrderLine, L_KnappLine);
            end;
        end;
    end;

    procedure RemoveWebOrder(_WebOrderNo: Code[250])
    var
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
        L_WebOrderLineNos: List of [Integer];
        L_WebOrderLineNo: Integer;
    begin
        L_PCConsolWebOrderLink.SetLoadFields("Web Order No.", "Web Order Line No.");
        L_PCConsolWebOrderLink.SetRange("Web Order No.", _WebOrderNo);
        if L_PCConsolWebOrderLink.FindSet() then
            repeat
                L_WebOrderLineNos.Add(L_PCConsolWebOrderLink."Web Order Line No.");
            until L_PCConsolWebOrderLink.Next() = 0;
        foreach L_WebOrderLineNo in L_WebOrderLineNos do
            RemoveWebOrderLink(_WebOrderNo, L_WebOrderLineNo);
    end;

    //Deletes the compared consolidated orders (with lines and web order links)
    procedure DeleteComparedOrders()
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_EntryNos: List of [Integer];
        L_EntryNo: Integer;
    begin
        L_PCConsolidatedOrder.SetLoadFields("Entry No.");
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Compared);
        if L_PCConsolidatedOrder.FindSet() then
            repeat
                L_EntryNos.Add(L_PCConsolidatedOrder."Entry No.");
            until L_PCConsolidatedOrder.Next() = 0;

        L_PCConsolidatedOrder.Reset();
        foreach L_EntryNo in L_EntryNos do
            if L_PCConsolidatedOrder.Get(L_EntryNo) then begin
                L_PCConsolidatedOrder.Delete(true);
                Commit();
            end;
    end;

    //Removes open web orders which are rejected, moved to handled or deleted (they will never get a Sales Order)
    procedure RemoveClosedWebOrders()
    var
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_InterimSH: Record "Interim Sales Header";
        L_WebOrderNos: List of [Code[250]];
        L_WebOrderNo: Code[250];
        L_LastWebOrderNo: Code[250];
        L_FirstRecord: Boolean;
    begin
        L_FirstRecord := true;
        L_PCConsolWebOrderLink.SetLoadFields("Web Order No.", "Web Order Line No.", "Header Entry No.");
        if L_PCConsolWebOrderLink.FindSet() then
            repeat
                if L_FirstRecord or (L_PCConsolWebOrderLink."Web Order No." <> L_LastWebOrderNo) then begin
                    L_FirstRecord := false;
                    L_LastWebOrderNo := L_PCConsolWebOrderLink."Web Order No.";
                    L_PCConsolidatedOrder.SetLoadFields(Status);
                    if L_PCConsolidatedOrder.Get(L_PCConsolWebOrderLink."Header Entry No.") then
                        if L_PCConsolidatedOrder.Status = L_PCConsolidatedOrder.Status::Open then begin
                            L_InterimSH.SetLoadFields(status);
                            if not L_InterimSH.Get(L_InterimSH."Document Type"::Order, L_LastWebOrderNo) then
                                L_WebOrderNos.Add(L_LastWebOrderNo)
                            else
                                if L_InterimSH.status <> L_InterimSH.status::Accepted then
                                    L_WebOrderNos.Add(L_LastWebOrderNo);
                        end;
                end;
            until L_PCConsolWebOrderLink.Next() = 0;
        foreach L_WebOrderNo in L_WebOrderNos do begin
            RemoveWebOrder(L_WebOrderNo);
            Commit();
        end;
    end;

    //Deletes all parallel consolidation data, the job consolidates all open web orders again on the next run
    procedure Rebuild()
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
    begin
        L_PCConsolWebOrderLink.DeleteAll();
        L_PCConsolidatedOrderLine.DeleteAll();
        L_PCConsolidatedOrder.DeleteAll();
    end;
    #EndRegion Remove / Clean up
}
