//Lines of a parallel consolidated order with the quantity found on the Sales Orders
page 90802 "PC Consolidated Order Subform"
{
    Caption = 'Lines';
    PageType = ListPart;
    SourceTable = "PC Consolidated Order Line";
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Lines)
            {
                field("Item No."; Rec."Item No.")
                {
                    ApplicationArea = All;
                }
                field("Item Description"; Rec."Item Description")
                {
                    ApplicationArea = All;
                }
                field(Quantity; Rec.Quantity)
                {
                    ApplicationArea = All;
                }
                field("Unit Price"; Rec."Unit Price")
                {
                    ApplicationArea = All;
                }
                field("SO Quantity"; Rec."SO Quantity")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the quantity of this item (same Knapp / Manual type) on the sales orders created by the OChannel process for the web orders of the group.';
                }
                field("Compare Result"; Rec."Compare Result")
                {
                    ApplicationArea = All;
                    StyleExpr = G_CompareStyle;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(WebOrderLines)
            {
                ApplicationArea = All;
                Caption = 'Web Order Lines';
                Image = Links;
                RunObject = page "PC Consol. Web Order Links";
                RunPageLink = "Header Entry No." = field("Header Entry No."), "Line No." = field("Line No.");
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        case Rec."Compare Result" of
            Rec."Compare Result"::Match:
                G_CompareStyle := 'Favorable';
            Rec."Compare Result"::Different, Rec."Compare Result"::"Not on Sales Order":
                G_CompareStyle := 'Unfavorable';
            else
                G_CompareStyle := 'Standard';
        end;
    end;

    var
        G_CompareStyle: Text;
}
