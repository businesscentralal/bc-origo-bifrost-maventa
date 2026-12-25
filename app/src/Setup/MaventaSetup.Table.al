namespace Origo.Bifrost.Maventa;

/// <summary>
/// One customer Maventa connection per code, per Business Central company. The row holds only secret references
/// (codes in Foundation's Secret Store under the C/ namespace), never a key or token value. New rows start disabled,
/// in the Test environment, with receiving Disabled and acknowledgement off.
/// </summary>
table 10075925 "Maventa Setup ori"
{
    Caption = 'Maventa Setup', Comment = 'is-IS=Uppsetning Maventa';
    DataClassification = SystemMetadata;
    DataPerCompany = true;
    Access = Public;
    Extensible = false;
    LookupPageId = "Maventa Setup ori";
    DrillDownPageId = "Maventa Setup ori";

    fields
    {
        field(10077806; Code; Code[20])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            NotBlank = true;
            ToolTip = 'Specifies the code of the customer Maventa connection.', Comment = 'is-IS=Tilgreinir kóða Maventa-tengingar viðskiptavinar.';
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
                    BumpCredentialRevision();
                end;
            end;
        }
        field(10077808; "Company Reference"; Guid)
        {
            Caption = 'Company Reference', Comment = 'is-IS=Tilvísun fyrirtækis';
            DataClassification = OrganizationIdentifiableInformation;
            ToolTip = 'Specifies the Maventa company UUID used as the client id of this connection.', Comment = 'is-IS=Tilgreinir UUID Maventa-fyrirtækis sem er notað sem biðlaraauðkenni þessarar tengingar.';

            trigger OnValidate()
            begin
                if "Company Reference" <> xRec."Company Reference" then begin
                    TestField(Enabled, false);
                    BumpCredentialRevision();
                end;
            end;
        }
        field(10077809; "User Secret Code"; Code[50])
        {
            Caption = 'User Secret Code', Comment = 'is-IS=Kóði notandalykils';
            Editable = false;
            ToolTip = 'Specifies the Secret Store code of the user API key. The key itself is never shown.', Comment = 'is-IS=Tilgreinir kóða notandalykils í leyndarmálageymslu. Lykillinn sjálfur er aldrei sýndur.';
        }
        field(10077810; "Vendor Secret Code"; Code[50])
        {
            Caption = 'Vendor Secret Code', Comment = 'is-IS=Kóði hugbúnaðarlykils';
            Editable = false;
            ToolTip = 'Specifies the Secret Store code of the vendor API key. The key itself is never shown.', Comment = 'is-IS=Tilgreinir kóða hugbúnaðarlykils í leyndarmálageymslu. Lykillinn sjálfur er aldrei sýndur.';
        }
        field(10077811; Enabled; Boolean)
        {
            Caption = 'Enabled', Comment = 'is-IS=Virkt';
            ToolTip = 'Specifies whether the connection is enabled.', Comment = 'is-IS=Tilgreinir hvort tengingin er virk.';

            trigger OnValidate()
            var
                MaventaToken: Codeunit "Maventa Token ori";
            begin
                if Enabled then
                    MaventaToken.CheckCanEnable(Environment, "Company Reference", "User Secret Code", "Vendor Secret Code", "Timeout Milliseconds", "Max File Bytes");
            end;
        }
        field(10077812; "Receiving Owner"; Enum "Maventa Receive Owner ori")
        {
            Caption = 'Receiving Owner', Comment = 'is-IS=Eigandi móttöku';
            ToolTip = 'Specifies which process imports received Maventa invoices into this company. Disabled until a person selects an owner.', Comment = 'is-IS=Tilgreinir hvaða ferli flytur mótteknir Maventa-reikninga inn í þetta fyrirtæki. Óvirkt þar til einstaklingur velur eiganda.';
            InitValue = Disabled;
        }
        field(10077813; "Acknowledge Enabled"; Boolean)
        {
            Caption = 'Acknowledge Enabled', Comment = 'is-IS=Staðfesting virk';
            ToolTip = 'Specifies whether received events are marked as handled in Maventa. The event state is shared with other integrations of the same Maventa company.', Comment = 'is-IS=Tilgreinir hvort mótteknir atburðir eru merktir sem afgreiddir í Maventa. Staða atburða er sameiginleg með öðrum tengingum sama Maventa-fyrirtækis.';
        }
        field(10077814; "Max File Bytes"; Integer)
        {
            Caption = 'Max File Bytes', Comment = 'is-IS=Hámarksstærð skrár (bæti)';
            ToolTip = 'Specifies the largest file in bytes. The default and upper limit is 10,485,760 bytes (10 MiB).', Comment = 'is-IS=Tilgreinir stærstu skrá í bætum. Sjálfgildi og efri mörk eru 10.485.760 bæti (10 MiB).';
            InitValue = 10485760;

            trigger OnValidate()
            var
                MaventaHttp: Codeunit "Maventa HTTP ori";
            begin
                MaventaHttp.CheckMaxFileBytes("Max File Bytes");
            end;
        }
        field(10077815; "Timeout Milliseconds"; Integer)
        {
            Caption = 'Timeout Milliseconds', Comment = 'is-IS=Tímamörk (millisekúndur)';
            ToolTip = 'Specifies the HTTP timeout in milliseconds. The default and upper limit is 30,000 ms.', Comment = 'is-IS=Tilgreinir tímamörk HTTP í millisekúndum. Sjálfgildi og efri mörk eru 30.000 ms.';
            InitValue = 30000;

            trigger OnValidate()
            var
                MaventaHttp: Codeunit "Maventa HTTP ori";
            begin
                MaventaHttp.CheckTimeout("Timeout Milliseconds");
            end;
        }
        field(10077816; "Token Secret Code"; Code[50])
        {
            Caption = 'Token Secret Code', Comment = 'is-IS=Kóði aðgangstóka';
            Editable = false;
            ToolTip = 'Specifies the Secret Store code of the cached access token. The token itself is never shown.', Comment = 'is-IS=Tilgreinir kóða vistaðs aðgangstóka í leyndarmálageymslu. Tókinn sjálfur er aldrei sýndur.';
        }
        field(10077817; "Token Expires At"; DateTime)
        {
            Caption = 'Token Expires At', Comment = 'is-IS=Tóki rennur út';
            Editable = false;
            ToolTip = 'Specifies when the cached access token expires.', Comment = 'is-IS=Tilgreinir hvenær vistaður aðgangstóki rennur út.';
        }
        field(10077818; "Credential Revision"; Integer)
        {
            Caption = 'Credential Revision', Comment = 'is-IS=Útgáfa auðkenna';
            Editable = false;
            ToolTip = 'Specifies the revision of the credentials. It changes when a key or the company reference changes and invalidates the token and open approvals.', Comment = 'is-IS=Tilgreinir útgáfu auðkenna. Hún breytist þegar lykill eða tilvísun fyrirtækis breytist og ógildir tókann og opin samþykki.';
        }
        field(10077819; "Token Scopes"; Text[500])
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
        "User Secret Code" := MaventaToken.SecretCode(false, Code, 'USER');
        "Vendor Secret Code" := MaventaToken.SecretCode(false, Code, 'VENDOR');
        "Token Secret Code" := MaventaToken.SecretCode(false, Code, 'TOKEN');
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
            MaventaApprovalMgt.CloseForDeletedConnection(false, Code);
        MaventaToken.UnregisterSecrets("User Secret Code", "Vendor Secret Code", "Token Secret Code");
    end;

    trigger OnRename()
    begin
        Error(RenameErr);
    end;

    var
        RenameErr: Label 'A Maventa connection cannot be renamed, because its secret references use the code. Create a new connection instead.', Comment = 'is-IS=Ekki er hægt að endurnefna Maventa-tengingu því tilvísanir í leyndarmál nota kóðann. Stofnaðu nýja tengingu í staðinn.';

    /// <summary>
    /// Clears the cached access token of this connection: its secret value, expiry and scope set.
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
