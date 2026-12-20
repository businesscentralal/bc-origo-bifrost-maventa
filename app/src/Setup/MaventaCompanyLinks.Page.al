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
    ModifyAllowed = false;
    DeleteAllowed = false;
    Extensible = false;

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
            }
            repeater(Links)
            {
                Editable = false;
                field("Partner Code"; Rec."Partner Code") { }
                field("Customer No."; Rec."Customer No.") { }
                field(LinkCountry; Rec.Country) { }
                field("Business Id"; Rec."Business Id") { }
                field("Provider State"; Rec."Provider State") { }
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
                    PartnerMgt.Adopt(PartnerCode, CustomerNo, AdoptionCountryCode, BusinessId);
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
        NoCapabilityErr: Label 'Assign the explicit Maventa partner read capability to open company links.', Comment = 'is-IS=Úthlutaðu sérstakri Maventa-lesheimild samstarfsaðila til að opna fyrirtækjatengingar.';

    trigger OnOpenPage()
    begin
        if not PartnerMgt.IsEnabled(false) then
            Error(NoCapabilityErr);
        CanAdminister := PartnerMgt.IsEnabled(true);
    end;

}
