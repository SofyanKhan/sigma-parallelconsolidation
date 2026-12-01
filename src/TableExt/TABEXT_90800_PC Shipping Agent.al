//Release cut-off of the parallel consolidation. Web orders created after this time are not consolidated into the
//PC tables on the day they are created, they are consolidated from the next day on (codeunit "PC Consolidation Mgt").
//Prefixed with PC: Pharma Documents already adds a "Release Cut-off Time" field to this table.
tableextension 90800 "PC Shipping Agent" extends "Shipping Agent"
{
    fields
    {
        field(90800; "PC Release Cut-off Time"; Time)
        {
            Caption = 'PC Release Cut-off Time';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the cut-off time of the parallel consolidation. Web orders with this shipping agent created after this time are not consolidated on the day they are created but from the next day on. Leave blank to apply no cut-off.';
        }
    }
}
