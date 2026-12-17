namespace Origo.Bifrost.Maventa;

/// <summary>
/// Pending and decided Maventa approvals. A person sees only the connection kinds they hold the capability for
/// (MAV Admin ori for customer connections, MAV PtnrAdmin ori for partner connections) and approves or refuses here.
/// The page is read-only; only its actions change an approval, through Maventa Approval Mgt ori.
/// </summary>
page 10075937 "Maventa Approvals ori"
{
    Caption = 'Maventa Approvals', Comment = 'is-IS=Maventa-samþykktir';
    PageType = List;
    SourceTable = "Maventa Approval ori";
    SourceTableView = sorting("Approval Id");
    UsageCategory = Lists;
    ApplicationArea = All;
    Extensible = false;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Approvals)
            {
                field("Connection Kind"; Rec."Connection Kind") { }
                field("Connection Code"; Rec."Connection Code") { }
                field(Operation; Rec.Operation) { }
                field(Summary; Rec.Summary) { }
                field(State; Rec.State) { }
                field("Expires At"; Rec."Expires At") { }
                field("Approved At"; Rec."Approved At") { }
                field("Request Id"; Rec."Request Id") { }
                field("Payload SHA256"; Rec."Payload SHA256") { }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Approve)
            {
                Caption = 'Approve', Comment = 'is-IS=Samþykkja';
                ToolTip = 'Approve this exact request for 15 minutes. You confirm the summary before it is approved.', Comment = 'is-IS=Samþykkja nákvæmlega þessa beiðni í 15 mínútur. Þú staðfestir samantektina áður en hún er samþykkt.';
                Image = Approve;

                trigger OnAction()
                begin
                    ApprovalMgt.Approve(Rec."Approval Id");
                    CurrPage.Update(false);
                end;
            }
            action(Refuse)
            {
                Caption = 'Refuse', Comment = 'is-IS=Hafna';
                ToolTip = 'Refuse this request. It can then never be sent with this approval.', Comment = 'is-IS=Hafna þessari beiðni. Þá er aldrei hægt að senda hana með þessari samþykkt.';
                Image = Reject;

                trigger OnAction()
                begin
                    ApprovalMgt.Refuse(Rec."Approval Id");
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(Approve_Promoted; Approve) { }
            actionref(Refuse_Promoted; Refuse) { }
        }
    }

    var
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        NoCapabilityErr: Label 'You need the permission set MAV Admin ori or MAV PtnrAdmin ori to see Maventa approvals.', Comment = 'is-IS=Þú þarft heimildasafnið MAV Admin ori eða MAV PtnrAdmin ori til að sjá Maventa-samþykktir.';

    trigger OnOpenPage()
    var
        Customer: Boolean;
        Partner: Boolean;
    begin
        Customer := ApprovalMgt.CanDecide(ApprovalMgt.CustomerKind());
        Partner := ApprovalMgt.CanDecide(ApprovalMgt.PartnerKind());
        if not (Customer or Partner) then
            Error(NoCapabilityErr);
        Rec.FilterGroup(2);
        if not Partner then
            Rec.SetRange("Connection Kind", ApprovalMgt.CustomerKind());
        if not Customer then
            Rec.SetRange("Connection Kind", ApprovalMgt.PartnerKind());
        Rec.FilterGroup(0);
    end;
}
