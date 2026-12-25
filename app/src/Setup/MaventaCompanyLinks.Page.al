namespace Origo.Bifrost.Maventa;

using Microsoft.Sales.Customer;

/// <summary>Local company links and person-confirmed adoption of an accessible existing company. No provider delete or authorization.</summary>
page 10075935 "Maventa Company Links ori"
{
    Caption = 'Maventa Company Links', Comment = 'is-IS=Maventa-fyrirtækjatengingar';
    PageType = List;
    SourceTable = "Maventa Company Link ori";
    UsageCategory = Lists;
    ApplicationArea = All;
    InsertAllowed = false;
    DeleteAllowed = false;
    Extensible = false;
    AboutTitle = 'About linking Maventa companies', Comment = 'is-IS=Um tengingu Maventa-fyrirtækja';
    AboutText = 'New company: create a user and the company with approval. Existing company: choose Link Existing Company. If your partner key cannot reach it, Maventa partner support adds your new user by hand; mark the request as sent, then link with the company UUID they send. To send from a company the app created, choose Set Up Connection.', Comment = 'is-IS=Nýtt fyrirtæki: stofnaðu notanda og fyrirtæki með samþykki. Fyrirliggjandi fyrirtæki: veldu Tengja fyrirliggjandi fyrirtæki. Ef samstarfsaðilalykillinn nær ekki til þess bætir þjónustuver samstarfsaðila Maventa nýja notandanum þínum við handvirkt; merktu beiðnina senda og tengdu svo með UUID fyrirtækisins sem þeir senda. Til að senda frá fyrirtæki sem forritið stofnaði skaltu velja Setja upp tengingu.';

    layout
    {
        area(Content)
        {
            group(Adoption)
            {
                Enabled = CanAdminister;
                Caption = 'Link an Existing Company', Comment = 'is-IS=Tengja fyrirliggjandi fyrirtæki';
                field(PartnerCode; PartnerCode)
                {
                    Caption = 'Partner Code', Comment = 'is-IS=Kóði samstarfsaðila';
                    ToolTip = 'Select the enabled partner connection in this management company.', Comment = 'is-IS=Veldu virka samstarfsaðilatengingu í þessu stjórnunarfyrirtæki.';
                    TableRelation = "Maventa Partner Setup ori".Code;
                }
                field(CustomerNo; CustomerNo)
                {
                    Caption = 'Customer No.', Comment = 'is-IS=Nr. viðskiptamanns';
                    ToolTip = 'Select a customer in the current Business Central company.', Comment = 'is-IS=Veldu viðskiptamann í núverandi Business Central-fyrirtæki.';
                    TableRelation = Customer."No.";
                }
                field(AdoptionCountry; AdoptionCountryCode)
                {
                    Caption = 'Country', Comment = 'is-IS=Land';
                    ToolTip = 'Enter the two-letter ISO country code of the existing company.', Comment = 'is-IS=Sláðu inn tveggja stafa ISO-landskóða fyrirliggjandi fyrirtækis.';
                }
                field(BusinessId; BusinessId)
                {
                    Caption = 'Business Id', Comment = 'is-IS=Kennitala';
                    ToolTip = 'Enter the business identifier, at most 30 characters. RESERVED alone never proves ownership.', Comment = 'is-IS=Sláðu inn kennitölu, að hámarki 30 stafi. Frátekin skráning ein og sér staðfestir aldrei eignarhald.';
                }
                field(SupportUser; SupportUserEmail)
                {
                    Caption = 'Maventa User', Comment = 'is-IS=Maventa-notandi';
                    ToolTip = 'Select the created Maventa user that Maventa partner support adds to the existing company.', Comment = 'is-IS=Veldu stofnaða Maventa-notandann sem þjónustuver samstarfsaðila Maventa bætir við fyrirliggjandi fyrirtækið.';
                    Editable = false;

                    trigger OnAssistEdit()
                    var
                        Approval: Record "Maventa Approval ori";
                    begin
                        Approval.FilterGroup(2);
                        Approval.SetRange("Connection Code", PartnerCode);
                        Approval.SetRange(Operation, PartnerMgt.TypeName(3));
                        Approval.SetRange(State, Approval.State::Completed);
                        Approval.FilterGroup(0);
                        if Page.RunModal(Page::"Maventa Approvals ori", Approval) <> Action::LookupOK then
                            exit;
                        SupportUserEmail := PartnerMgt.SupportUserEmail(PartnerCode, Approval."Approval Id");
                        SupportApprovalId := Approval."Approval Id";
                    end;
                }
                field(CompanyId; CompanyIdText)
                {
                    Caption = 'Company UUID', Comment = 'is-IS=UUID fyrirtækis';
                    ToolTip = 'Enter the company UUID that Maventa partner support sent. It is masked and used only to link the company.', Comment = 'is-IS=Sláðu inn UUID fyrirtækisins sem þjónustuver samstarfsaðila Maventa sendi. Það er hulið og aðeins notað til að tengja fyrirtækið.';
                    ExtendedDatatype = Masked;
                }
            }
            group(ConnectionSetup)
            {
                Enabled = CanAdminister;
                Caption = 'Set Up a Connection', Comment = 'is-IS=Setja upp tengingu';
                field(NewConnectionCode; NewConnectionCode)
                {
                    Caption = 'Connection Code', Comment = 'is-IS=Kóði tengingar';
                    ToolTip = 'Enter the code of the new customer connection. It is used only when no connection has the company of the selected link.', Comment = 'is-IS=Sláðu inn kóða nýju viðskiptavinatengingarinnar. Hann er aðeins notaður þegar engin tenging er með fyrirtæki völdu tengingarinnar.';
                }
            }
            repeater(Links)
            {
                Editable = false;
                field("Partner Code"; Rec."Partner Code") { }
                field("Customer No."; Rec."Customer No.") { }
                field(LinkCountry; Rec.Country) { }
                field("Business Id"; Rec."Business Id") { }
                field(LinkStatus; LinkStatusText)
                {
                    Caption = 'Status', Comment = 'is-IS=Staða';
                    ToolTip = 'Specifies whether the row waits for Maventa support, or the company state at Maventa.', Comment = 'is-IS=Tilgreinir hvort línan bíður þjónustuvers Maventa, eða stöðu fyrirtækisins hjá Maventa.';
                }
                field("Support Requested At"; Rec."Support Requested At") { }
                field("Support User Email"; Rec."Support User Email") { }
                field(Adopted; Rec.Adopted) { }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(LinkExisting)
            {
                Enabled = CanAdminister;
                Caption = 'Link Existing Company', Comment = 'is-IS=Tengja fyrirliggjandi fyrirtæki';
                ToolTip = 'Check availability, list reachable companies and confirm the matching local link. No provider company is created or changed.', Comment = 'is-IS=Athugaðu framboð, sýndu aðgengileg fyrirtæki og staðfestu samsvarandi staðbundna tengingu. Ekkert fyrirtæki hjá þjónustuveitanda er stofnað eða breytt.';
                Image = Link;

                trigger OnAction()
                begin
                    PartnerMgt.ShowLinked(PartnerMgt.Adopt(PartnerCode, CustomerNo, AdoptionCountryCode, BusinessId));
                    CurrPage.Update(false);
                end;
            }
            action(MarkSent)
            {
                Enabled = CanAdminister;
                Caption = 'Mark Request Sent', Comment = 'is-IS=Merkja beiðni senda';
                ToolTip = 'Record that you sent the request to Maventa partner support. The app sends nothing.', Comment = 'is-IS=Skrá að þú hafir sent beiðnina til þjónustuvers samstarfsaðila Maventa. Forritið sendir ekkert.';
                Image = SendTo;

                trigger OnAction()
                begin
                    PartnerMgt.MarkRequestSent(PartnerCode, CustomerNo, SupportApprovalId);
                    CurrPage.Update(false);
                end;
            }
            action(LinkWithId)
            {
                Enabled = CanAdminister;
                Caption = 'Link with Company UUID', Comment = 'is-IS=Tengja með UUID fyrirtækis';
                ToolTip = 'Check the registration number behind the company UUID from Maventa support and link the customer. No company is created or authorized.', Comment = 'is-IS=Athuga kennitöluna að baki UUID fyrirtækisins frá þjónustuveri Maventa og tengja viðskiptamanninn. Ekkert fyrirtæki er stofnað eða auðkennt.';
                Image = LinkAccount;

                trigger OnAction()
                var
                    LinkId: Guid;
                begin
                    LinkId := PartnerMgt.LinkWithCompanyId(PartnerCode, CustomerNo, SupportApprovalId, CompanyIdText);
                    if not IsNullGuid(LinkId) then
                        Clear(CompanyIdText);
                    PartnerMgt.ShowLinked(LinkId);
                    CurrPage.Update(false);
                end;
            }
            action(SetUpConnection)
            {
                Enabled = CanAdminister;
                Caption = 'Set Up Connection', Comment = 'is-IS=Setja upp tengingu';
                ToolTip = 'Create or fill the customer connection of the selected company with the stored keys, check the company at Maventa and enable it. No key is shown.', Comment = 'is-IS=Stofna eða fylla út viðskiptavinatengingu valda fyrirtækisins með vistuðu lyklunum, athuga fyrirtækið hjá Maventa og virkja hana. Enginn lykill er sýndur.';
                Image = Setup;

                trigger OnAction()
                begin
                    PartnerMgt.SetUpConnection(Rec."Link Id", NewConnectionCode);
                    CurrPage.Update(false);
                end;
            }
        }
    }

    var
        PartnerMgt: Codeunit "Maventa Partner Mgt ori";
        PartnerCode: Code[20];
        CustomerNo: Code[20];
        AdoptionCountryCode: Code[2];
        BusinessId: Text[250];
        CanAdminister: Boolean;
        NewConnectionCode: Code[20];
        SupportApprovalId: Guid;
        SupportUserEmail: Text;
        CompanyIdText: Text[50];
        LinkStatusText: Text;
        WaitingLbl: Label 'Waiting for Maventa support', Comment = 'is-IS=Bíður eftir þjónustuveri Maventa';
        NoCapabilityErr: Label 'Assign the explicit Maventa partner read capability to open company links.', Comment = 'is-IS=Úthlutaðu sérstakri Maventa-lesheimild samstarfsaðila til að opna fyrirtækjatengingar.';

    trigger OnOpenPage()
    begin
        if not PartnerMgt.IsEnabled(false) then
            Error(NoCapabilityErr);
        CanAdminister := PartnerMgt.IsEnabled(true);
    end;

    trigger OnAfterGetRecord()
    begin
        if Rec."Support Requested At" <> 0DT then
            LinkStatusText := WaitingLbl
        else
            LinkStatusText := Rec."Provider State";
    end;

}
