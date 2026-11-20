permissionset 90800 "PC Consolidation"
{
    Assignable = true;
    Caption = 'Parallel Consolidation';
    Permissions =
        tabledata "PC Consolidated Order" = RIMD,
        tabledata "PC Consolidated Order Line" = RIMD,
        tabledata "PC Consol. Web Order Link" = RIMD,
        table "PC Consolidated Order" = X,
        table "PC Consolidated Order Line" = X,
        table "PC Consol. Web Order Link" = X,
        codeunit "PC Consolidation Mgt" = X,
        codeunit "PC Compare Mgt" = X,
        codeunit "PC Consolidation Job" = X,
        page "PC Consolidated Order List" = X,
        page "PC Consolidated Order Card" = X,
        page "PC Consolidated Order Subform" = X,
        page "PC Consolidation Summary" = X,
        page "PC Consol. Web Order Links" = X;
}
