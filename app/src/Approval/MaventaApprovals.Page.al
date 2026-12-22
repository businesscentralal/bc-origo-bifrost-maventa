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
                field("Outcome HTTP Status"; Rec."Outcome HTTP Status") { Editable = false; }
                field(RefusalReason; Refusal.Display(Rec."Refusal Reason", Rec."Outcome HTTP Status", false))
                {
                    Caption = 'Refusal Reason', Comment = 'is-IS=Ástæða höfnunar';
                    ToolTip = 'Specifies the sanitized reason recorded for the refused call.', Comment = 'is-IS=Tilgreinir hreinsaða ástæðu sem skráð er fyrir höfnun aðgerðar.';
                    Editable = false;
                }
                field(State; Rec.State) { }
                field("Expires At"; Rec."Expires At") { }
                field("Approved At"; Rec."Approved At") { }
                field("Request Id"; Rec."Request Id") { }
                field("Payload SHA256"; Rec."Payload SHA256") { }
            }
            group(ExactDraft)
            {
                Caption = 'Exact Request Draft', Comment = 'is-IS=Nákvæm beiðnidrög';
                field(Draft; DraftText)
                {
                    Caption = 'Request Draft', Comment = 'is-IS=Beiðnidrög';
                    ToolTip = 'Review every field of the exact request before approving it. Credential values are never part of this draft.', Comment = 'is-IS=Farðu yfir alla reiti nákvæmlega þessarar beiðni áður en hún er samþykkt. Auðkennisgildi eru aldrei hluti þessara draga.';
                    MultiLine = true;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(StoreUserKey)
            {
                Enabled = CanResolveUser;
                Caption = 'Store User Key', Comment = 'is-IS=Vista notandalykil';
                ToolTip = 'Resolve an unknown user creation by entering its key in the secure dialog. This never creates another user.', Comment = 'is-IS=Leystu óvissa notandastofnun með því að slá inn lykil hennar í örugga glugganum. Þetta stofnar aldrei annan notanda.';
                Image = EncryptionKeys;

                trigger OnAction()
                begin
                    PartnerMgt.ResolveUser(Rec."Approval Id", true);
                    CurrPage.Update(false);
                end;
            }
            action(CloseNotCreated)
            {
                Enabled = CanResolveUser;
                Caption = 'Close as Not Created', Comment = 'is-IS=Loka sem óstofnuðu';
                ToolTip = 'Close an unknown user intent only after confirming with Maventa that no user was created. Confirmation defaults to Cancel.', Comment = 'is-IS=Lokaðu óvissri notandabeiðni aðeins eftir staðfestingu hjá Maventa að enginn notandi hafi verið stofnaður. Sjálfgefið svar er Hætta við.';
                Image = Close;

                trigger OnAction()
                begin
                    PartnerMgt.ResolveUser(Rec."Approval Id", false);
                    CurrPage.Update(false);
                end;
            }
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
        Refusal: Codeunit "Maventa Refusal ori";
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        ApprovalMgt: Codeunit "Maventa Approval Mgt ori";
        DraftText: Text;
        CanResolveUser: Boolean;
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

    trigger OnAfterGetCurrRecord()
    var
        DraftStream: InStream;
    begin
        Clear(DraftText);
        Rec.CalcFields("Canonical Request");
        Rec."Canonical Request".CreateInStream(DraftStream, TextEncoding::UTF8);
        DraftStream.ReadText(DraftText);
        CanResolveUser := ApprovalMgt.CanDecide(ApprovalMgt.PartnerKind()) and
            (Rec."Connection Kind" = ApprovalMgt.PartnerKind()) and
            (Rec.Operation = 'Maventa.PartnerUser.Create') and (Rec.State = Rec.State::Unknown);
    end;
}
