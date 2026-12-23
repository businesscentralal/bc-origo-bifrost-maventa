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
    ModifyAllowed = true;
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
                field(CompanyNameField; DisplayCompanyName)
                {
                    Editable = false;
                    Caption = 'Company Name', Comment = 'is-IS=Heiti fyrirtækis';
                    ToolTip = 'Specifies the name of the customer whose Maventa company is authorized.', Comment = 'is-IS=Tilgreinir heiti viðskiptamannsins sem Maventa-fyrirtækið er auðkennt fyrir.';
                }
                field(RegistrationNoField; DisplayRegistrationNo)
                {
                    Editable = false;
                    Caption = 'Registration Number', Comment = 'is-IS=Kennitala';
                    ToolTip = 'Specifies the Registration Number being authorized.', Comment = 'is-IS=Tilgreinir kennitöluna sem er auðkennd.';
                }
                field(AcknowledgedField; Acknowledged)
                {
                    Editable = CanAdminister;
                    Caption = 'I have verified that this Registration Number belongs to this company in the Icelandic company and VAT registry.', Comment = 'is-IS=Ég hef staðfest í fyrirtækjaskrá og virðisaukaskattsskrá að þessi kennitala tilheyri þessu fyrirtæki.';
                    ToolTip = 'Tick after you verified this Registration Number in the Icelandic company and VAT registry. The confirm actions are enabled only for a ticked row; any change to the company, customer or Registration Number clears the tick.', Comment = 'is-IS=Hakaðu við eftir að þú hefur athugað þessa kennitölu í fyrirtækjaskrá og virðisaukaskattsskrá. Staðfestingaraðgerðirnar eru aðeins virkar fyrir línu sem er hakað við; allar breytingar á fyrirtækinu, viðskiptamanninum eða kennitölunni hreinsa hakið.';

                    trigger OnValidate()
                    begin
                        AuthMgt.Acknowledge(Rec, Acknowledged);
                        CurrPage.Update(false);
                    end;
                }
                field(InventedCompanyField; InventedCompany)
                {
                    Visible = ShowInventedCompany;
                    Editable = CanAcknowledgeInvented;
                    Caption = 'This is an invented test company. I have checked that this Registration Number is not in the Icelandic company registry.', Comment = 'is-IS=Þetta er tilbúið prófunarfyrirtæki. Ég hef staðfest að þessi kennitala er ekki í fyrirtækjaskrá.';
                    ToolTip = 'Tick only for an invented company in the Maventa Test environment, after you checked that the Registration Number is not in the Icelandic company registry. It replaces the registry acknowledgement; any change to the company, customer or Registration Number clears the tick.', Comment = 'is-IS=Hakaðu aðeins við fyrir tilbúið fyrirtæki í prófunarumhverfi Maventa, eftir að þú hefur athugað að kennitalan er ekki í fyrirtækjaskrá. Þetta kemur í stað staðfestingar í skrá; allar breytingar á fyrirtækinu, viðskiptamanninum eða kennitölunni hreinsa hakið.';

                    trigger OnValidate()
                    begin
                        AuthMgt.AcknowledgeInventedCompany(Rec, InventedCompany);
                        CurrPage.Update(false);
                    end;
                }
                field(AcknowledgementMethodField; ActiveMethod)
                {
                    Editable = false;
                    Caption = 'Acknowledgement Method', Comment = 'is-IS=Aðferð staðfestingar';
                    ToolTip = 'Specifies what the person acknowledged: verified in the registry, or an invented test company that is not in the registry (Maventa Test environment only).', Comment = 'is-IS=Tilgreinir hvað einstaklingurinn staðfesti: athugað í skrá, eða tilbúið prófunarfyrirtæki sem er ekki í skránni (aðeins í prófunarumhverfi Maventa).';
                }
                field("Acknowledged By"; Rec."Acknowledged By") { Editable = false; }
                field("Acknowledged At"; Rec."Acknowledged At") { Editable = false; }
                field("Request Id"; Rec."Request Id") { Editable = false; }
                field("Partner Code"; Rec."Partner Code") { Editable = false; }
                field("Outcome HTTP Status"; Rec."Outcome HTTP Status") { Editable = false; }
                field(RefusalReason; Refusal.Display(Rec."Refusal Reason", Rec."Outcome HTTP Status", false))
                {
                    Caption = 'Refusal Reason', Comment = 'is-IS=Ástæða höfnunar';
                    ToolTip = 'Specifies the sanitized reason recorded for the refused call.', Comment = 'is-IS=Tilgreinir hreinsaða ástæðu sem skráð er fyrir höfnun aðgerðar.';
                    Editable = false;
                }
                field(State; Rec.State) { Editable = false; }
                field("Provider State"; Rec."Provider State") { Editable = false; }
                field("Contact Email"; Rec."Contact Email") { Editable = false; }
                field(Locale; Rec.Locale) { Editable = false; }
                field("Confirmed At"; Rec."Confirmed At") { Editable = false; }
                field("Expires At"; Rec."Expires At") { Editable = false; }
                field("Identity Check Reference"; Rec."Identity Check Reference") { Editable = false; }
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
                Enabled = CanConfirm;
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
                Enabled = CanConfirm;
                Caption = 'Confirm Company Authorisation', Comment = 'is-IS=Staðfesta auðkenningu fyrirtækis';
                ToolTip = 'Re-check the kennitala, confirm in your name and send the authorization of this company to Maventa. Authorization always uses EN. Icelandic companies cannot sign by e-mail.', Comment = 'is-IS=Athuga kennitöluna aftur, staðfesta í þínu nafni og senda auðkenningu þessa fyrirtækis til Maventa. Auðkenning notar alltaf EN. Íslensk fyrirtæki geta ekki undirritað með tölvupósti.';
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
                ToolTip = 'Send one authorization for 1 to 50 selected companies that were confirmed separately and share partner and contact e-mail. Authorization always uses EN.', Comment = 'is-IS=Senda eina auðkenningu fyrir 1 til 50 valin fyrirtæki sem voru staðfest hvert fyrir sig og deila samstarfsaðila og netfangi tengiliðar. Auðkenning notar alltaf EN.';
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
        Refusal: Codeunit "Maventa Refusal ori";
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        CanAdminister: Boolean;
        CanConfirm: Boolean;
        Acknowledged: Boolean;
        InventedCompany: Boolean;
        ShowInventedCompany: Boolean;
        CanAcknowledgeInvented: Boolean;
        ActiveMethod: Enum "Maventa Ack Method ori";
        DisplayCompanyName: Text;
        DisplayRegistrationNo: Text;
        NoCapabilityErr: Label 'Assign the explicit Maventa partner capability to open Maventa Authorizations.', Comment = 'is-IS=Úthlutaðu sérstakri Maventa-samstarfsaðilaheimild til að opna Maventa-auðkenningar.';

    trigger OnOpenPage()
    begin
        if not PartnerMgt.IsEnabled(false) then
            Error(NoCapabilityErr);
        CanAdminister := PartnerMgt.IsEnabled(true);
        ShowInventedCompany := AuthMgt.HasEnabledTestConnection();
    end;

    trigger OnAfterGetRecord()
    begin
        Acknowledged := Rec."Registry Acknowledged";
        ActiveMethod := AuthMgt.ActiveMethod(Rec);
        InventedCompany := ActiveMethod = ActiveMethod::"Invented Test Company";
        CanAcknowledgeInvented := CanAdminister and AuthMgt.IsTestConnection(Rec."Partner Code");
        AuthMgt.GetDisplay(Rec, DisplayCompanyName, DisplayRegistrationNo);
    end;

    trigger OnAfterGetCurrRecord()
    begin
        CanConfirm := CanAdminister and (AuthMgt.ActiveMethod(Rec) <> Enum::"Maventa Ack Method ori"::" ");
        CanAcknowledgeInvented := CanAdminister and AuthMgt.IsTestConnection(Rec."Partner Code");
    end;
}
