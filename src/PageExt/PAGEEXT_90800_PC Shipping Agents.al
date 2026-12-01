pageextension 90800 "PC Shipping Agents" extends "Shipping Agents"
{
    layout
    {
        addlast(Control1)
        {
            field("PC Release Cut-off Time"; Rec."PC Release Cut-off Time")
            {
                ApplicationArea = All;
            }
        }
    }
}
