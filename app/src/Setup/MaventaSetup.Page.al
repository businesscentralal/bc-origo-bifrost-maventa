namespace Origo.Bifrost.Maventa;

/// <summary>
/// Customer Maventa connections of this company. Keys are entered through Foundation's shared secret dialog and are never shown;
/// Test Connection reads the Maventa test account and returns no credential. Needs the permission set MAV Admin ori.
/// </summary>
page 10075933 "Maventa Setup ori"
{
    Caption = 'Maventa Setup', Comment = 'is-IS=Uppsetning Maventa';
    PageType = List;
    SourceTable = "Maventa Setup ori";
    UsageCategory = Administration;
    ApplicationArea = All;
    Extensible = false;
    DelayedInsert = true;
    AboutTitle = 'Maventa connections', Comment = 'is-IS=Maventa-tengingar';
    AboutText = 'Set up the Maventa connections of this company. Keys are stored in the Bifrost secret store and are never shown again. New connections start disabled in the Test environment. Allow HttpClient Requests must be on for Bifrost Maventa in Extension Management.', Comment = 'is-IS=Settu upp Maventa-tengingar þessa fyrirtækis. Lyklar eru vistaðir í leyndarmálageymslu Bifröst og eru aldrei sýndir aftur. Nýjar tengingar byrja óvirkar í Prófunarumhverfi. Leyfa HttpClient-beiðnir verður að vera virkt fyrir Bifröst Maventa í Viðbótastjórnun.';

    layout
    {
        area(Content)
        {
            repeater(Connections)
            {
                field("Code"; Rec.Code) { }
                field(Environment; Rec.Environment) { }
                field("Company Reference"; Rec."Company Reference") { }
                field(UserKeySet; UserKeySet)
                {
                    Caption = 'User Key Set', Comment = 'is-IS=Notandalykill skráður';
                    ToolTip = 'Specifies whether the user API key is stored. The key itself is never shown.', Comment = 'is-IS=Tilgreinir hvort notandalykill (API) er vistaður. Lykillinn sjálfur er aldrei sýndur.';
                    Editable = false;
                }
                field(VendorKeySet; VendorKeySet)
                {
                    Caption = 'Vendor Key Set', Comment = 'is-IS=Hugbúnaðarlykill skráður';
                    ToolTip = 'Specifies whether the vendor API key is stored. The key itself is never shown.', Comment = 'is-IS=Tilgreinir hvort hugbúnaðarlykill (API) er vistaður. Lykillinn sjálfur er aldrei sýndur.';
                    Editable = false;
                }
                field(Enabled; Rec.Enabled) { }
                field("Receiving Owner"; Rec."Receiving Owner") { }
                field("Max File Bytes"; Rec."Max File Bytes") { }
                field("Timeout Milliseconds"; Rec."Timeout Milliseconds") { }
                field("Credential Revision"; Rec."Credential Revision") { }
                field("Token Expires At"; Rec."Token Expires At") { }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(SetUserKey)
            {
                Caption = 'Set User Key', Comment = 'is-IS=Skrá notandalykil';
                ToolTip = 'Enter the Maventa user API key of the connection in the secret dialog. The value is never shown again.', Comment = 'is-IS=Skráðu notandalykil (API) tengingarinnar í leyndarmálagluggann. Gildið er aldrei sýnt aftur.';
                Image = EncryptionKeys;

                trigger OnAction()
                begin
                    if MaventaToken.SetKeyFromDialog(false, Rec.Code, false) then
                        CurrPage.Update(false);
                end;
            }
            action(SetVendorKey)
            {
                Caption = 'Set Vendor Key', Comment = 'is-IS=Skrá hugbúnaðarlykil';
                ToolTip = 'Enter the Maventa vendor API key of the connection in the secret dialog. The value is never shown again.', Comment = 'is-IS=Skráðu hugbúnaðarlykil (API) tengingarinnar í leyndarmálagluggann. Gildið er aldrei sýnt aftur.';
                Image = EncryptionKeys;

                trigger OnAction()
                begin
                    if MaventaToken.SetKeyFromDialog(false, Rec.Code, true) then
                        CurrPage.Update(false);
                end;
            }
            action(UnlinkVendor)
            {
                Caption = 'Unlink Vendor', Comment = 'is-IS=Aftengja hugbúnað';
                ToolTip = 'Unlink the configured vendor only after a person confirms. The default is Cancel. Read the status afterwards; an uncertain write is never automatically repeated.', Comment = 'is-IS=Aftengja uppsettan hugbúnað aðeins eftir staðfestingu einstaklings. Sjálfgefið er Hætta við. Lesa stöðuna á eftir; óviss skrif eru aldrei endurtekin sjálfkrafa.';
                Image = UnLinkAccount;
                trigger OnAction()
                var
                    VendorLink: Codeunit "Mav Vendor Link Impl ori";
                begin
                    VendorLink.Unlink(Rec.Code);
                end;
            }
            action(Webhook)
            {
                Caption = 'Webhook', Comment = 'is-IS=Vefkrókur';
                ToolTip = 'Show the webhooks of the connection''s company at Maventa, and register or delete one. Maventa calls a webhook as soon as a document is received.', Comment = 'is-IS=Sýna vefkróka fyrirtækis tengingarinnar hjá Maventa og skrá eða eyða vefkrók. Maventa kallar á vefkrók um leið og skjal berst.';
                Image = LinkWeb;

                trigger OnAction()
                var
                    Webhooks: Page "Maventa Webhooks ori";
                begin
                    Webhooks.SetConnection(Rec.Code);
                    Webhooks.Run();
                end;
            }
            action(TestConnection)
            {
                Caption = 'Test Connection', Comment = 'is-IS=Prófa tengingu';
                ToolTip = 'Sign in to the Maventa test server with the connection and read its account. No key or token is shown.', Comment = 'is-IS=Skrá inn á prófunarþjón Maventa með tengingunni og lesa reikning hennar. Enginn lykill eða tóki er sýndur.';
                Image = TestDatabase;

                trigger OnAction()
                begin
                    Message(MaventaToken.TestConnection(false, Rec.Code));
                    CurrPage.Update(false);
                end;
            }
        }
        area(Navigation)
        {
            action(PartnerSetup)
            {
                Caption = 'Partner Setup', Comment = 'is-IS=Uppsetning samstarfsaðila';
                ToolTip = 'Open the Maventa partner connections. Needs the permission set MAV PtnrAdmin ori.', Comment = 'is-IS=Opna Maventa-tengingar samstarfsaðila. Krefst heimildasafnsins MAV PtnrAdmin ori.';
                Image = Setup;
                RunObject = page "Maventa Partner Setup ori";
            }
            action(Approvals)
            {
                Caption = 'Approvals', Comment = 'is-IS=Samþykktir';
                ToolTip = 'Open the Maventa approvals you can decide.', Comment = 'is-IS=Opna Maventa-samþykktir sem þú getur afgreitt.';
                Image = Approvals;
                RunObject = page "Maventa Approvals ori";
            }
        }
        area(Promoted)
        {
            actionref(TestConnection_Promoted; TestConnection) { }
            actionref(SetUserKey_Promoted; SetUserKey) { }
            actionref(SetVendorKey_Promoted; SetVendorKey) { }
            actionref(Webhook_Promoted; Webhook) { }
        }
    }

    var
        MaventaToken: Codeunit "Maventa Token ori";
        UserKeySet: Boolean;
        VendorKeySet: Boolean;

    trigger OnOpenPage()
    begin
        MaventaToken.CheckCapability(false);
    end;

    trigger OnAfterGetRecord()
    begin
        UserKeySet := MaventaToken.IsKeySet(Rec."User Secret Code");
        VendorKeySet := MaventaToken.IsKeySet(Rec."Vendor Secret Code");
    end;
}
