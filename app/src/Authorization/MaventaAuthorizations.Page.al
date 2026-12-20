namespace Origo.Bifrost.Maventa;

using Microsoft.Sales.Customer;

/// <summary>
/// Person-operated Maventa company authorization: add a customer, confirm each company after the kennitala check in our own records,
/// and send the single or selected authorization. Only these actions can call the authorization endpoints. Icelandic companies are
/// never offered signing by e-mail.
/// </summary>
page 10075938 "Maventa Authorizations ori"
{
    Caption = 'Maventa Authorizations', Comment = 'is-IS=Maventa-auðkenningar';
    PageType = List;
    SourceTable = "Maventa Auth Request ori";
    UsageCategory = Lists;
    ApplicationArea = All;
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            group(AddCustomerGroup)
            {
                Enabled = CanAdminister;
                Caption = 'Add Customer', Comment = 'is-IS=Bæta við viðskiptamanni';
                field(PartnerCodeField; PartnerCode)
                {
                    Caption = 'Partner Code', Comment = 'is-IS=Kóði samstarfsaðila';
                    ToolTip = 'Select the enabled partner connection in this management company.', Comment = 'is-IS=Veldu virka samstarfsaðilatengingu í þessu stjórnunarfyrirtæki.';
                    TableRelation = "Maventa Partner Setup ori".Code;
                }
                field(CustomerNoField; CustomerNo)
                {
                    Caption = 'Customer No.', Comment = 'is-IS=Nr. viðskiptamanns';
                    ToolTip = 'Select a customer whose registration number holds the kennitala of the Icelandic company.', Comment = 'is-IS=Veldu viðskiptamann sem hefur kennitölu íslenska fyrirtækisins skráða.';
                    TableRelation = Customer."No.";
                }
            }
            repeater(Rows)
            {
                Editable = false;
                field("Request Id"; Rec."Request Id") { }
                field("Partner Code"; Rec."Partner Code") { }
                field(State; Rec.State) { }
                field("Provider State"; Rec."Provider State") { }
                field("Contact Email"; Rec."Contact Email") { }
                field(Locale; Rec.Locale) { }
                field("Confirmed At"; Rec."Confirmed At") { }
                field("Identity Check Reference"; Rec."Identity Check Reference") { }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(AddCustomer)
            {
                Enabled = CanAdminister;
                Caption = 'Add Customer', Comment = 'is-IS=Bæta við viðskiptamanni';
                ToolTip = 'Check the customer kennitala at Maventa. An existing company is linked after your confirmation; a new one is created through the person-approved create on Maventa Approvals.', Comment = 'is-IS=Athugaðu kennitölu viðskiptamannsins hjá Maventa. Fyrirliggjandi fyrirtæki er tengt eftir staðfestingu þína; nýtt er stofnað með stofnun sem einstaklingur samþykkir á síðunni Maventa-samþykktir.';
                Image = NewCustomer;

                trigger OnAction()
                begin
                    AuthMgt.AddCustomer(PartnerCode, CustomerNo);
                    CurrPage.Update(false);
                end;
            }
            action(RefreshStatus)
            {
                Caption = 'Refresh Status', Comment = 'is-IS=Uppfæra stöðu';
                ToolTip = 'Read the actual company state from Maventa. Only UNVERIFIED companies can be activated.', Comment = 'is-IS=Lesa raunverulega stöðu fyrirtækisins frá Maventa. Aðeins fyrirtæki með stöðuna UNVERIFIED er hægt að virkja.';
                Image = Refresh;

                trigger OnAction()
                begin
                    AuthMgt.RefreshStatus(Rec);
                    CurrPage.Update(false);
                end;
            }
            action(ConfirmCompany)
            {
                Enabled = CanAdminister;
                Caption = 'Confirm Company for Batch', Comment = 'is-IS=Staðfesta fyrirtæki fyrir runu';
                ToolTip = 'Re-check the kennitala in our own records and confirm this company in your name for a later batch. Nothing is sent.', Comment = 'is-IS=Athuga kennitöluna aftur í eigin gögnum og staðfesta þetta fyrirtæki í þínu nafni fyrir síðari runu. Ekkert er sent.';
                Image = Approve;

                trigger OnAction()
                begin
                    AuthMgt.ConfirmRow(Rec);
                    CurrPage.Update(false);
                end;
            }
            action(ActivateCompany)
            {
                Enabled = CanAdminister;
                Caption = 'Confirm Company Authorisation', Comment = 'is-IS=Staðfesta auðkenningu fyrirtækis';
                ToolTip = 'Re-check the kennitala, confirm in your name and send the authorization of this company to Maventa. Icelandic companies cannot sign by e-mail.', Comment = 'is-IS=Athuga kennitöluna aftur, staðfesta í þínu nafni og senda auðkenningu þessa fyrirtækis til Maventa. Íslensk fyrirtæki geta ekki undirritað með tölvupósti.';
                Image = Approval;

                trigger OnAction()
                begin
                    AuthMgt.ActivateSingle(Rec);
                    CurrPage.Update(false);
                end;
            }
            action(ActivateSelected)
            {
                Enabled = CanAdminister;
                Caption = 'Confirm Selected Authorisations', Comment = 'is-IS=Staðfesta valdar auðkenningar';
                ToolTip = 'Send one authorization for 1 to 50 selected companies that were confirmed separately and share partner, contact e-mail and locale.', Comment = 'is-IS=Senda eina auðkenningu fyrir 1 til 50 valin fyrirtæki sem voru staðfest hvert fyrir sig og deila samstarfsaðila, netfangi tengiliðar og tungumáli.';
                Image = SendApprovalRequest;

                trigger OnAction()
                var
                    Selected: Record "Maventa Auth Request ori";
                begin
                    CurrPage.SetSelectionFilter(Selected);
                    AuthMgt.ActivateBatch(Selected);
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(ActivateCompany_Promoted; ActivateCompany) { }
            actionref(ActivateSelected_Promoted; ActivateSelected) { }
            actionref(RefreshStatus_Promoted; RefreshStatus) { }
        }
    }

    var
        AuthMgt: Codeunit "Maventa Auth Mgt ori";
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        CanAdminister: Boolean;
        NoCapabilityErr: Label 'Assign the explicit Maventa partner capability to open Maventa Authorizations.', Comment = 'is-IS=Úthlutaðu sérstakri Maventa-samstarfsaðilaheimild til að opna Maventa-auðkenningar.';

    trigger OnOpenPage()
    begin
        if not PartnerMgt.IsEnabled(false) then
            Error(NoCapabilityErr);
        CanAdminister := PartnerMgt.IsEnabled(true);
    end;
}
