namespace Origo.Bifrost.Maventa;

/// <summary>
/// One partner Maventa connection per code, per Business Central company. It is separate from the customer setup:
/// its secret references use the P/ namespace and it is reached only with the partner capability (MAV PtnrAdmin ori).
/// The row holds only secret references, never a key or token value. New rows start disabled in the Test environment.
/// </summary>
table 10075926 "Maventa Partner Setup ori"
{
    Caption = 'Maventa Partner Setup', Comment = 'is-IS=Uppsetning Maventa-samstarfsaðila';
    DataClassification = SystemMetadata;
    DataPerCompany = true;
    Access = Public;
    Extensible = false;
    LookupPageId = "Maventa Partner Setup ori";
    DrillDownPageId = "Maventa Partner Setup ori";

    fields
    {
        field(10077806; Code; Code[20])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            NotBlank = true;
            ToolTip = 'Specifies the code of the partner Maventa connection.', Comment = 'is-IS=Tilgreinir kóða Maventa-tengingar samstarfsaðila.';
        }
        field(10077807; Environment; Enum "Maventa Environment ori")
        {
            Caption = 'Environment', Comment = 'is-IS=Umhverfi';
            ToolTip = 'Specifies the Maventa environment. Only Test is available until the production release.', Comment = 'is-IS=Tilgreinir Maventa-umhverfið. Aðeins Prófun er í boði þar til útgáfa í raunumhverfi liggur fyrir.';
            InitValue = Test;

            trigger OnValidate()
            begin
                if Environment <> xRec.Environment then begin
                    TestField(Enabled, false);
                    ClearTokenCache();
                end;
            end;
        }
        field(10077808; "Partner Company Reference"; Guid)
        {
            Caption = 'Partner Company Reference', Comment = 'is-IS=Tilvísun fyrirtækis samstarfsaðila';
            DataClassification = OrganizationIdentifiableInformation;
            ToolTip = 'Specifies the Maventa partner company UUID used as the client id of this connection.', Comment = 'is-IS=Tilgreinir UUID Maventa-fyrirtækis samstarfsaðila sem er notað sem biðlaraauðkenni þessarar tengingar.';

            trigger OnValidate()
            begin
                if "Partner Company Reference" <> xRec."Partner Company Reference" then begin
                    TestField(Enabled, false);
                    BumpCredentialRevision();
                end;
            end;
        }
        field(10077809; "User Secret Code"; Code[50])
        {
            Caption = 'User Secret Code', Comment = 'is-IS=Kóði notandalykils';
            Editable = false;
            ToolTip = 'Specifies the Secret Store code of the partner user API key. The key itself is never shown.', Comment = 'is-IS=Tilgreinir kóða notandalykils samstarfsaðila í leyndarmálageymslu. Lykillinn sjálfur er aldrei sýndur.';
        }
        field(10077810; "Vendor Secret Code"; Code[50])
        {
            Caption = 'Vendor Secret Code', Comment = 'is-IS=Kóði hugbúnaðarlykils';
            Editable = false;
            ToolTip = 'Specifies the Secret Store code of the partner vendor API key. The key itself is never shown.', Comment = 'is-IS=Tilgreinir kóða hugbúnaðarlykils samstarfsaðila í leyndarmálageymslu. Lykillinn sjálfur er aldrei sýndur.';
        }
        field(10077811; Enabled; Boolean)
        {
            Caption = 'Enabled', Comment = 'is-IS=Virkt';
            ToolTip = 'Specifies whether the partner connection is enabled.', Comment = 'is-IS=Tilgreinir hvort tenging samstarfsaðila er virk.';

            trigger OnValidate()
            var
                MaventaToken: Codeunit "Maventa Token ori";
                MaventaHttp: Codeunit "Maventa HTTP ori";
            begin
                if Enabled then
                    MaventaToken.CheckCanEnable(Environment, "Partner Company Reference", "User Secret Code", "Vendor Secret Code", MaventaHttp.DefaultTimeout(), MaventaHttp.DefaultMaxFileBytes());
            end;
        }
        field(10077812; "Billing Company Reference"; Guid)
        {
            Caption = 'Billing Company Reference', Comment = 'is-IS=Tilvísun reikningsfyrirtækis';
            DataClassification = OrganizationIdentifiableInformation;
            ToolTip = 'Specifies the Maventa company UUID used for partner billing reports.', Comment = 'is-IS=Tilgreinir UUID Maventa-fyrirtækis sem er notað fyrir reikningsskýrslur samstarfsaðila.';

            trigger OnValidate()
            begin
                if "Billing Company Reference" <> xRec."Billing Company Reference" then
                    ClearTokenCache();
            end;
        }
        field(10077813; "Token Secret Code"; Code[50])
        {
            Caption = 'Token Secret Code', Comment = 'is-IS=Kóði aðgangstóka';
            Editable = false;
            ToolTip = 'Specifies the Secret Store code of the cached access token. The token itself is never shown.', Comment = 'is-IS=Tilgreinir kóða vistaðs aðgangstóka í leyndarmálageymslu. Tókinn sjálfur er aldrei sýndur.';
        }
        field(10077814; "Token Expires At"; DateTime)
        {
            Caption = 'Token Expires At', Comment = 'is-IS=Tóki rennur út';
            Editable = false;
            ToolTip = 'Specifies when the cached access token expires.', Comment = 'is-IS=Tilgreinir hvenær vistaður aðgangstóki rennur út.';
        }
        field(10077815; "Credential Revision"; Integer)
        {
            Caption = 'Credential Revision', Comment = 'is-IS=Útgáfa auðkenna';
            Editable = false;
            ToolTip = 'Specifies the revision of the credentials. It changes when a key or the company reference changes and invalidates the token and open approvals.', Comment = 'is-IS=Tilgreinir útgáfu auðkenna. Hún breytist þegar lykill eða tilvísun fyrirtækis breytist og ógildir tókann og opin samþykki.';
        }
        field(10077816; "Token Scopes"; Text[500])
        {
            Caption = 'Token Scopes', Comment = 'is-IS=Heimildir tóka';
            Editable = false;
            ToolTip = 'Specifies the scope set the cached access token was requested and granted for.', Comment = 'is-IS=Tilgreinir heimildirnar sem vistaður aðgangstóki var beðinn um og fékk.';
        }
    }

    keys
    {
        key(PK; Code)
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        TestField(Code);
        MaventaToken.CheckConnectionCode(Code);
        "User Secret Code" := MaventaToken.SecretCode(true, Code, 'USER');
        "Vendor Secret Code" := MaventaToken.SecretCode(true, Code, 'VENDOR');
        "Token Secret Code" := MaventaToken.SecretCode(true, Code, 'TOKEN');
        MaventaToken.RegisterSecrets("User Secret Code", "Vendor Secret Code", "Token Secret Code");
        Enabled := false;
    end;

    trigger OnModify()
    begin
        if Enabled then
            TestField(Environment, Environment::Test);
    end;

    trigger OnDelete()
    var
        MaventaToken: Codeunit "Maventa Token ori";
        MaventaApprovalMgt: Codeunit "Maventa Approval Mgt ori";
    begin
        if not Rec.IsTemporary() then
            MaventaApprovalMgt.CloseForDeletedConnection(true, Code);
        MaventaToken.UnregisterSecrets("User Secret Code", "Vendor Secret Code", "Token Secret Code");
    end;

    trigger OnRename()
    begin
        Error(RenameErr);
    end;

    var
        RenameErr: Label 'A Maventa connection cannot be renamed, because its secret references use the code. Create a new connection instead.', Comment = 'is-IS=Ekki er hægt að endurnefna Maventa-tengingu því tilvísanir í leyndarmál nota kóðann. Stofnaðu nýja tengingu í staðinn.';

    /// <summary>
    /// Clears the cached access token of this partner connection: its secret value, expiry and scope set.
    /// </summary>
    procedure ClearTokenCache()
    var
        MaventaToken: Codeunit "Maventa Token ori";
    begin
        MaventaToken.ClearToken("Token Secret Code");
        "Token Expires At" := 0DT;
        "Token Scopes" := '';
    end;

    /// <summary>
    /// Raises the credential revision and clears the token cache. Open approvals bound to the old revision no longer match.
    /// </summary>
    procedure BumpCredentialRevision()
    begin
        "Credential Revision" += 1;
        ClearTokenCache();
    end;
}
