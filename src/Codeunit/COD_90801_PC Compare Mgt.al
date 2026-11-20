//Compares the parallel consolidated orders of a group with the Sales Orders created by the OChannel process
//(Report 90000 "Process Web Orders") for the same web orders, then closes the group (Status = Compared).
//Sales Orders of a web order are found through the OChannel "Web Buffer" (Web Document No. -> Sales Document No.).
//Results:
//  Line:  "SO Quantity" + Compare Result (Match / Different / Not on Sales Order / Skipped (no Gen. Prod. Posting Group))
//  Order: "Matched Sales Order No." = Sales Order with exactly the same items and quantities (same Knapp / Manual type)
//  Group: Compare Result Match / Different / No Sales Order + Remark (order counts, line differences, extra items, missing web orders)
//Read only on Sales Header / Sales Line / Web Buffer / Interim tables. Not a SingleInstance codeunit.
codeunit 90801 "PC Compare Mgt"
{
    var
        LifeRayNormalOrderTxt: Label 'LifeRayNormalOrder', Locked = true;
        KnappTxt: Label 'K', Locked = true;
        ManualTxt: Label 'M', Locked = true;
        RemarkTxt: Label 'Knapp %1 cons / %2 SO, Manual %3 cons / %4 SO, Qty differences %5, Not on SO %6, Extra on SO %7, Web orders without SO %8, Web orders on SO not consolidated %9', Comment = '%1..%9 = counts';

    //True when the OChannel process created a Sales Order for (a web order of) the group
    procedure GroupHasSalesOrder(_GroupEntryNo: Integer): Boolean
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
    begin
        L_PCConsolidatedOrder.SetLoadFields("Entry No.");
        L_PCConsolidatedOrder.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
        L_PCConsolidatedOrder.SetRange("Group Entry No.", _GroupEntryNo);
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Open);
        if L_PCConsolidatedOrder.FindSet() then
            repeat
                L_PCConsolWebOrderLink.Reset();
                L_PCConsolWebOrderLink.SetLoadFields("Web Order No.");
                L_PCConsolWebOrderLink.SetCurrentKey("Header Entry No.", "Line No.");
                L_PCConsolWebOrderLink.SetRange("Header Entry No.", L_PCConsolidatedOrder."Entry No.");
                if L_PCConsolWebOrderLink.FindFirst() then
                    if WebOrderHasSalesOrder(L_PCConsolWebOrderLink."Web Order No.") then
                        exit(true);
            until L_PCConsolidatedOrder.Next() = 0;
        exit(false);
    end;

    //Compares all open groups whose Sales Orders are created. Commit after each group.
    procedure CompareProcessedGroups()
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_Groups: List of [Integer];
        L_GroupEntryNo: Integer;
        L_LastGroupEntryNo: Integer;
    begin
        L_PCConsolidatedOrder.SetLoadFields("Group Entry No.");
        L_PCConsolidatedOrder.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Open);
        L_LastGroupEntryNo := -1;
        if L_PCConsolidatedOrder.FindSet() then
            repeat
                if L_PCConsolidatedOrder."Group Entry No." <> L_LastGroupEntryNo then begin
                    L_LastGroupEntryNo := L_PCConsolidatedOrder."Group Entry No.";
                    L_Groups.Add(L_LastGroupEntryNo);
                end;
            until L_PCConsolidatedOrder.Next() = 0;

        foreach L_GroupEntryNo in L_Groups do
            if GroupHasSalesOrder(L_GroupEntryNo) then begin
                CompareGroup(L_GroupEntryNo);
                Commit();
            end;
    end;

    procedure CompareGroup(_GroupEntryNo: Integer)
    var
        L_PCConsolidatedOrder: Record "PC Consolidated Order";
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_PCConsolWebOrderLink: Record "PC Consol. Web Order Link";
        L_Item: Record Item;
        L_PCConsolidationMgt: Codeunit "PC Consolidation Mgt";
        L_GroupWebOrders: Dictionary of [Code[250], Boolean];
        L_SalesOrders: Dictionary of [Code[20], Boolean];
        L_SOQty: Dictionary of [Text, Decimal];
        L_SOSignatures: Dictionary of [Text, Text];
        L_MatchedSalesOrders: Dictionary of [Code[20], Boolean];
        L_WebOrderNo: Code[250];
        L_SalesOrderNo: Code[20];
        L_Key: Text;
        L_Signature: Text;
        L_ExtraItems: Text;
        L_Remark: Text;
        L_Qty: Decimal;
        L_KnappSalesOrders: Integer;
        L_ManualSalesOrders: Integer;
        L_KnappOrders: Integer;
        L_ManualOrders: Integer;
        L_LineDifferences: Integer;
        L_NotOnSalesOrder: Integer;
        L_ExtraOnSalesOrder: Integer;
        L_WebOrdersWithoutSO: Integer;
        L_WebOrdersNotConsolidated: Integer;
        L_GroupResult: Option " ",Match,Different,"No Sales Order";
        L_LineResult: Option " ",Match,Different,"Not on Sales Order","Skipped (no Gen. Prod. Posting Group)";
        L_MatchedSONo: Code[20];
    begin
        //Same as OChannel at the time of SO creation: Knapp setup checked again and Knapp batches re-packed
        L_PCConsolidationMgt.RefreshGroup(_GroupEntryNo);

        //Web orders of the group
        L_PCConsolidatedOrder.SetCurrentKey("Group Entry No.", "Knapp Order", "Changed UnitPrice", "Batch No.");
        L_PCConsolidatedOrder.SetRange("Group Entry No.", _GroupEntryNo);
        L_PCConsolidatedOrder.SetRange(Status, L_PCConsolidatedOrder.Status::Open);
        if not L_PCConsolidatedOrder.FindSet() then
            exit;
        repeat
            if L_PCConsolidatedOrder."Knapp Order" then
                L_KnappOrders += 1
            else
                L_ManualOrders += 1;
            L_PCConsolWebOrderLink.Reset();
            L_PCConsolWebOrderLink.SetLoadFields("Web Order No.");
            L_PCConsolWebOrderLink.SetCurrentKey("Header Entry No.", "Line No.");
            L_PCConsolWebOrderLink.SetRange("Header Entry No.", L_PCConsolidatedOrder."Entry No.");
            if L_PCConsolWebOrderLink.FindSet() then
                repeat
                    if not L_GroupWebOrders.ContainsKey(L_PCConsolWebOrderLink."Web Order No.") then
                        L_GroupWebOrders.Add(L_PCConsolWebOrderLink."Web Order No.", true);
                until L_PCConsolWebOrderLink.Next() = 0;
        until L_PCConsolidatedOrder.Next() = 0;

        //Sales Orders of the web orders
        foreach L_WebOrderNo in L_GroupWebOrders.Keys() do
            if not AddSalesOrdersOfWebOrder(L_WebOrderNo, L_SalesOrders) then
                L_WebOrdersWithoutSO += 1;

        if L_SalesOrders.Count() = 0 then
            L_GroupResult := L_GroupResult::"No Sales Order"
        else begin
            //Web orders on the Sales Orders which are not in the parallel consolidation (e.g. arrived after the last consolidation run)
            L_WebOrdersNotConsolidated := CountWebOrdersNotConsolidated(L_SalesOrders, L_GroupWebOrders);

            //Quantity per Knapp/Manual + item + changed price on the Sales Orders, and the line signature of each Sales Order
            foreach L_SalesOrderNo in L_SalesOrders.Keys() do
                AddSalesOrder(L_SalesOrderNo, L_SOQty, L_SOSignatures, L_KnappSalesOrders, L_ManualSalesOrders);

            //Compare the lines
            if L_PCConsolidatedOrder.FindSet() then
                repeat
                    L_PCConsolidatedOrderLine.Reset();
                    L_PCConsolidatedOrderLine.SetRange("Header Entry No.", L_PCConsolidatedOrder."Entry No.");
                    if L_PCConsolidatedOrderLine.FindSet() then
                        repeat
                            L_Key := LineKey(L_PCConsolidatedOrder."Knapp Order", L_PCConsolidatedOrderLine."Item No.", L_PCConsolidatedOrderLine."Changed UnitPrice", L_PCConsolidatedOrderLine."Unit Price");
                            Clear(L_Qty);
                            if L_SOQty.Get(L_Key, L_Qty) then
                                L_SOQty.Remove(L_Key);
                            L_PCConsolidatedOrderLine."SO Quantity" := L_Qty;

                            //OChannel skips items without Gen. Prod. Posting Group
                            L_Item.SetLoadFields("Gen. Prod. Posting Group");
                            if (not L_Item.Get(L_PCConsolidatedOrderLine."Item No.")) or (L_Item."Gen. Prod. Posting Group" = '') then
                                L_LineResult := L_LineResult::"Skipped (no Gen. Prod. Posting Group)"
                            else
                                if L_Qty = L_PCConsolidatedOrderLine.Quantity then
                                    L_LineResult := L_LineResult::Match
                                else
                                    if L_Qty = 0 then begin
                                        L_LineResult := L_LineResult::"Not on Sales Order";
                                        L_NotOnSalesOrder += 1;
                                    end else begin
                                        L_LineResult := L_LineResult::Different;
                                        L_LineDifferences += 1;
                                    end;
                            L_PCConsolidatedOrderLine."Compare Result" := L_LineResult;
                            L_PCConsolidatedOrderLine.Modify();
                        until L_PCConsolidatedOrderLine.Next() = 0;
                until L_PCConsolidatedOrder.Next() = 0;

            //Items on the Sales Orders which are not in the consolidated orders
            foreach L_Key in L_SOQty.Keys() do
                if L_SOQty.Get(L_Key) <> 0 then begin
                    L_ExtraOnSalesOrder += 1;
                    if StrLen(L_ExtraItems) < 100 then
                        L_ExtraItems += ' ' + L_Key + ' x ' + Format(L_SOQty.Get(L_Key));
                end;

            if (L_LineDifferences = 0) and (L_NotOnSalesOrder = 0) and (L_ExtraOnSalesOrder = 0) and
               (L_KnappOrders = L_KnappSalesOrders) and (L_ManualOrders = L_ManualSalesOrders) and
               (L_WebOrdersWithoutSO = 0) and (L_WebOrdersNotConsolidated = 0)
            then
                L_GroupResult := L_GroupResult::Match
            else
                L_GroupResult := L_GroupResult::Different;
        end;

        L_Remark := StrSubstNo(RemarkTxt, L_KnappOrders, L_KnappSalesOrders, L_ManualOrders, L_ManualSalesOrders, L_LineDifferences, L_NotOnSalesOrder, L_ExtraOnSalesOrder, L_WebOrdersWithoutSO, L_WebOrdersNotConsolidated);
        if L_ExtraItems <> '' then
            L_Remark += ' | Extra on SO:' + L_ExtraItems;

        //Result on every consolidated order of the group, exact Sales Order per consolidated order, close the group
        if L_PCConsolidatedOrder.FindSet() then
            repeat
                Clear(L_MatchedSONo);
                L_Signature := OrderSignature(L_PCConsolidatedOrder."Entry No.", L_PCConsolidatedOrder."Knapp Order");
                foreach L_SalesOrderNo in L_SalesOrders.Keys() do
                    if (L_MatchedSONo = '') and (not L_MatchedSalesOrders.ContainsKey(L_SalesOrderNo)) then
                        if L_SOSignatures.Get(L_SalesOrderNo) = L_Signature then begin
                            L_MatchedSONo := L_SalesOrderNo;
                            L_MatchedSalesOrders.Add(L_SalesOrderNo, true);
                        end;

                L_PCConsolidatedOrder."Matched Sales Order No." := L_MatchedSONo;
                L_PCConsolidatedOrder."Compare Result" := L_GroupResult;
                L_PCConsolidatedOrder."Group Sales Orders" := L_SalesOrders.Count();
                L_PCConsolidatedOrder."Group Consolidated Orders" := L_KnappOrders + L_ManualOrders;
                L_PCConsolidatedOrder."Compare Remark" := CopyStr(L_Remark, 1, MaxStrLen(L_PCConsolidatedOrder."Compare Remark"));
                L_PCConsolidatedOrder."Compared At" := CurrentDateTime();
                L_PCConsolidatedOrder.Status := L_PCConsolidatedOrder.Status::Compared;
                L_PCConsolidatedOrder.Modify();

                L_PCConsolidatedOrderLine.Reset();
                L_PCConsolidatedOrderLine.SetRange("Header Entry No.", L_PCConsolidatedOrder."Entry No.");
                if not L_PCConsolidatedOrderLine.IsEmpty then
                    L_PCConsolidatedOrderLine.ModifyAll(Closed, true);
            until L_PCConsolidatedOrder.Next() = 0;
    end;

    local procedure WebOrderHasSalesOrder(_WebOrderNo: Code[250]): Boolean
    var
        L_WebBuffer: Record "Web Buffer";
    begin
        L_WebBuffer.SetRange("Web Document No.", _WebOrderNo);
        L_WebBuffer.SetFilter("Sales Document No.", '<>%1', LifeRayNormalOrderTxt);
        exit(not L_WebBuffer.IsEmpty);
    end;

    local procedure AddSalesOrdersOfWebOrder(_WebOrderNo: Code[250]; var _SalesOrders: Dictionary of [Code[20], Boolean]): Boolean
    var
        L_WebBuffer: Record "Web Buffer";
        L_SalesHeader: Record "Sales Header";
        L_Found: Boolean;
    begin
        L_WebBuffer.SetRange("Web Document No.", _WebOrderNo);
        L_WebBuffer.SetFilter("Sales Document No.", '<>%1', LifeRayNormalOrderTxt);
        if L_WebBuffer.FindSet() then
            repeat
                L_SalesHeader.SetLoadFields("Document Type", "No.");
                if L_SalesHeader.Get(L_SalesHeader."Document Type"::Order, L_WebBuffer."Sales Document No.") then begin
                    L_Found := true;
                    if not _SalesOrders.ContainsKey(L_SalesHeader."No.") then
                        _SalesOrders.Add(L_SalesHeader."No.", true);
                end;
            until L_WebBuffer.Next() = 0;
        exit(L_Found);
    end;

    local procedure CountWebOrdersNotConsolidated(var _SalesOrders: Dictionary of [Code[20], Boolean]; var _GroupWebOrders: Dictionary of [Code[250], Boolean]): Integer
    var
        L_WebBuffer: Record "Web Buffer";
        L_Counted: Dictionary of [Code[250], Boolean];
        L_SalesOrderNo: Code[20];
        L_Result: Integer;
    begin
        foreach L_SalesOrderNo in _SalesOrders.Keys() do begin
            L_WebBuffer.Reset();
            L_WebBuffer.SetRange("Sales Document No.", L_SalesOrderNo);
            if L_WebBuffer.FindSet() then
                repeat
                    if not _GroupWebOrders.ContainsKey(L_WebBuffer."Web Document No.") then
                        if not L_Counted.ContainsKey(L_WebBuffer."Web Document No.") then begin
                            L_Counted.Add(L_WebBuffer."Web Document No.", true);
                            L_Result += 1;
                        end;
                until L_WebBuffer.Next() = 0;
        end;
        exit(L_Result);
    end;

    //Adds the item quantities of a Sales Order and its line signature
    local procedure AddSalesOrder(_SalesOrderNo: Code[20]; var _SOQty: Dictionary of [Text, Decimal]; var _SOSignatures: Dictionary of [Text, Text]; var _KnappSalesOrders: Integer; var _ManualSalesOrders: Integer)
    var
        L_SalesHeader: Record "Sales Header";
        L_SalesLine: Record "Sales Line";
        L_TempBuffer: Record "PC Consolidated Order Line" temporary;
        L_Key: Text;
        L_Qty: Decimal;
        L_LineNo: Integer;
    begin
        L_SalesHeader.SetLoadFields("Document Type", "No.", "Knapp Order");
        if not L_SalesHeader.Get(L_SalesHeader."Document Type"::Order, _SalesOrderNo) then
            exit;
        if L_SalesHeader."Knapp Order" then
            _KnappSalesOrders += 1
        else
            _ManualSalesOrders += 1;

        L_SalesLine.SetLoadFields("Document Type", "Document No.", "Line No.", Type, "No.", Quantity, "Unit Price", "Changed UnitPrice");
        L_SalesLine.SetRange("Document Type", L_SalesLine."Document Type"::Order);
        L_SalesLine.SetRange("Document No.", _SalesOrderNo);
        L_SalesLine.SetRange(Type, L_SalesLine.Type::Item);
        if L_SalesLine.FindSet() then
            repeat
                L_Key := LineKey(L_SalesHeader."Knapp Order", L_SalesLine."No.", L_SalesLine."Changed UnitPrice", L_SalesLine."Unit Price");
                if _SOQty.Get(L_Key, L_Qty) then
                    _SOQty.Set(L_Key, L_Qty + L_SalesLine.Quantity)
                else
                    _SOQty.Add(L_Key, L_SalesLine.Quantity);

                //Buffer sorted by item for the signature
                L_TempBuffer.Reset();
                L_TempBuffer.SetRange("Item No.", L_SalesLine."No.");
                if L_TempBuffer.FindFirst() then begin
                    L_TempBuffer.Quantity += L_SalesLine.Quantity;
                    L_TempBuffer.Modify();
                end else begin
                    L_LineNo += 1;
                    L_TempBuffer.Init();
                    L_TempBuffer."Header Entry No." := 0;
                    L_TempBuffer."Line No." := L_LineNo;
                    L_TempBuffer."Item No." := L_SalesLine."No.";
                    L_TempBuffer.Quantity := L_SalesLine.Quantity;
                    L_TempBuffer.Insert();
                end;
            until L_SalesLine.Next() = 0;

        _SOSignatures.Add(_SalesOrderNo, BufferSignature(L_TempBuffer, L_SalesHeader."Knapp Order"));
    end;

    //Signature = Knapp/Manual + item:qty sorted by item
    local procedure OrderSignature(_HeaderEntryNo: Integer; _KnappOrder: Boolean): Text
    var
        L_PCConsolidatedOrderLine: Record "PC Consolidated Order Line";
        L_TempBuffer: Record "PC Consolidated Order Line" temporary;
        L_LineNo: Integer;
    begin
        L_PCConsolidatedOrderLine.SetRange("Header Entry No.", _HeaderEntryNo);
        if L_PCConsolidatedOrderLine.FindSet() then
            repeat
                L_TempBuffer.Reset();
                L_TempBuffer.SetRange("Item No.", L_PCConsolidatedOrderLine."Item No.");
                if L_TempBuffer.FindFirst() then begin
                    L_TempBuffer.Quantity += L_PCConsolidatedOrderLine.Quantity;
                    L_TempBuffer.Modify();
                end else begin
                    L_LineNo += 1;
                    L_TempBuffer.Init();
                    L_TempBuffer."Header Entry No." := 0;
                    L_TempBuffer."Line No." := L_LineNo;
                    L_TempBuffer."Item No." := L_PCConsolidatedOrderLine."Item No.";
                    L_TempBuffer.Quantity := L_PCConsolidatedOrderLine.Quantity;
                    L_TempBuffer.Insert();
                end;
            until L_PCConsolidatedOrderLine.Next() = 0;
        exit(BufferSignature(L_TempBuffer, _KnappOrder));
    end;

    local procedure BufferSignature(var _TempBuffer: Record "PC Consolidated Order Line" temporary; _KnappOrder: Boolean): Text
    var
        L_Signature: TextBuilder;
    begin
        if _KnappOrder then
            L_Signature.Append(KnappTxt)
        else
            L_Signature.Append(ManualTxt);
        _TempBuffer.Reset();
        _TempBuffer.SetCurrentKey("Group Entry No.", "Item No.", "Changed UnitPrice", "Unit Price");
        if _TempBuffer.FindSet() then
            repeat
                L_Signature.Append('|' + _TempBuffer."Item No." + ':' + Format(_TempBuffer.Quantity, 0, 9));
            until _TempBuffer.Next() = 0;
        exit(L_Signature.ToText());
    end;

    local procedure LineKey(_KnappOrder: Boolean; _ItemNo: Code[20]; _ChangedUnitPrice: Boolean; _UnitPrice: Decimal): Text
    var
        L_Key: Text;
    begin
        if _KnappOrder then
            L_Key := KnappTxt
        else
            L_Key := ManualTxt;
        L_Key += ' ' + _ItemNo;
        if _ChangedUnitPrice then
            L_Key += ' @' + Format(_UnitPrice, 0, 9);
        exit(L_Key);
    end;
}
