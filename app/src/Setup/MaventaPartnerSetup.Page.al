namespace Origo.Bifrost.Maventa;

/// <summary>
/// Maventa partner connections of this company, separate from the customer connections. Keys are entered through Foundation's
/// shared secret dialog and are never shown; Test Connection returns no credential. Needs the permission set MAV PtnrAdmin ori,
/// which is assigned explicitly and is never part of a customer role.
/// </summary>
page 10075934 "Maventa Partner Setup ori"
{
    Caption = 'Maventa Partner Setup', Comment = 'is-IS=Uppsetning Maventa-samstarfsaðila';
    PageType = List;
    SourceTable = "Maventa Partner Setup ori";
    UsageCategory = Administration;
    ApplicationArea = All;
    Extensible = false;
    DelayedInsert = true;
    AboutTitle = 'Maventa partner connections', Comment = 'is-IS=Maventa-tengingar samstarfsaðila';
    AboutText = 'Set up the Maventa partner connections of this company. Keys are stored in the Bifrost secret store and are never shown again. New connections start disabled in the Test environment. Allow HttpClient Requests must be on for Bifrost Maventa in Extension Management.', Comment = 'is-IS=Settu upp Maventa-tengingar samstarfsaðila fyrir þetta fyrirtækis. Lyklar eru vistaðir í leyndarmálageymslu Bifröst og eru aldrei sýndir aftur. Nýjar tengingar byrja óvirkar í Prófunarumhverfi. Leyfa HttpClient-beiðnir verður að vera virkt fyrir Bifröst Maventa í Viðbótastjórnun.';

    layout
    {
        area(Content)
        {
            repeater(Connections)
            {
                field("Code"; Rec.Code) { }
                field(Environment; Rec.Environment) { }
                field("Partner Company Reference"; Rec."Partner Company Reference") { }
                field("Billing Company Reference"; Rec."Billing Company Reference") { }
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
                    if MaventaToken.SetKeyFromDialog(true, Rec.Code, false) then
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
                    if MaventaToken.SetKeyFromDialog(true, Rec.Code, true) then
                        CurrPage.Update(false);
                end;
            }
            action(TestConnection)
            {
                Caption = 'Test Connection', Comment = 'is-IS=Prófa tengingu';
                ToolTip = 'Sign in to the Maventa test server with the connection and read its account. No key or token is shown.', Comment = 'is-IS=Skrá inn á prófunarþjón Maventa með tengingunni og lesa reikning hennar. Enginn lykill eða tóki er sýndur.';
                Image = TestDatabase;

                trigger OnAction()
                begin
                    Message(MaventaToken.TestConnection(true, Rec.Code));
                    CurrPage.Update(false);
                end;
            }
        }
        area(Navigation)
        {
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
        }
    }

    var
        MaventaToken: Codeunit "Maventa Token ori";
        UserKeySet: Boolean;
        VendorKeySet: Boolean;

    trigger OnOpenPage()
    begin
        MaventaToken.CheckCapability(true);
    end;

    trigger OnAfterGetRecord()
    begin
        UserKeySet := MaventaToken.IsKeySet(Rec."User Secret Code");
        VendorKeySet := MaventaToken.IsKeySet(Rec."Vendor Secret Code");
    end;
}
