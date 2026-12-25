namespace Origo.Bifrost.Maventa;

/// <summary>Per-company partner ownership and onboarding references. Customer roles have no access; generic writes are restricted.</summary>
table 10075927 "Maventa Company Link ori"
{
    Access = Public;
    Caption = 'Maventa Company Link', Comment = 'is-IS=Maventa-fyrirtækjatenging';
    DataClassification = SystemMetadata;
    DataPerCompany = true;
    Extensible = false;

    fields
    {
        field(10077806; "Link Id"; Guid)
        {
            Caption = 'Link Id', Comment = 'is-IS=Auðkenni tengingar';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the link id of the company link.', Comment = 'is-IS=Tilgreinir gildið auðkenni tengingar fyrir fyrirtækjatenginguna.';
        }
        field(10077807; "Partner Code"; Code[20])
        {
            Caption = 'Partner Code', Comment = 'is-IS=Kóði samstarfsaðila';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the partner code of the company link.', Comment = 'is-IS=Tilgreinir gildið kóði samstarfsaðila fyrir fyrirtækjatenginguna.';
        }
        field(10077808; "Environment"; Enum "Maventa Environment ori")
        {
            Caption = 'Environment', Comment = 'is-IS=Umhverfi';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the environment of the company link.', Comment = 'is-IS=Tilgreinir gildið umhverfi fyrir fyrirtækjatenginguna.';
        }
        field(10077809; "Provider Company Id"; Guid)
        {
            Caption = 'Provider Company Id', Comment = 'is-IS=Auðkenni fyrirtækis hjá þjónustuveitanda';
            DataClassification = OrganizationIdentifiableInformation;
            ToolTip = 'Specifies the provider company id of the company link.', Comment = 'is-IS=Tilgreinir gildið auðkenni fyrirtækis hjá þjónustuveitanda fyrir fyrirtækjatenginguna.';
        }
        field(10077810; "BC Company Id"; Guid)
        {
            Caption = 'BC Company Id', Comment = 'is-IS=Auðkenni BC-fyrirtækis';
            DataClassification = OrganizationIdentifiableInformation;
            ToolTip = 'Specifies the bc company id of the company link.', Comment = 'is-IS=Tilgreinir gildið auðkenni bc-fyrirtækis fyrir fyrirtækjatenginguna.';
        }
        field(10077811; "Customer No."; Code[20])
        {
            Caption = 'Customer No.', Comment = 'is-IS=Nr. viðskiptamanns';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the customer no. of the company link.', Comment = 'is-IS=Tilgreinir gildið nr. viðskiptamanns fyrir fyrirtækjatenginguna.';
        }
        field(10077812; "Country"; Code[2])
        {
            Caption = 'Country', Comment = 'is-IS=Land';
            DataClassification = CustomerContent;
            ToolTip = 'Specifies the country of the company link.', Comment = 'is-IS=Tilgreinir gildið land fyrir fyrirtækjatenginguna.';
        }
        field(10077813; "Business Id"; Text[30])
        {
            Caption = 'Business Id', Comment = 'is-IS=Kennitala';
            DataClassification = OrganizationIdentifiableInformation;
            ToolTip = 'Specifies the business id of the company link.', Comment = 'is-IS=Tilgreinir gildið kennitala fyrir fyrirtækjatenginguna.';
        }
        field(10077814; "Provider State"; Text[30])
        {
            Caption = 'Provider State', Comment = 'is-IS=Staða hjá þjónustuveitanda';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the provider state of the company link.', Comment = 'is-IS=Tilgreinir gildið staða hjá þjónustuveitanda fyrir fyrirtækjatenginguna.';
        }
        field(10077815; "User Secret Code"; Code[50])
        {
            Caption = 'User Secret Code', Comment = 'is-IS=Kóði notandalykils';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the user secret code of the company link.', Comment = 'is-IS=Tilgreinir gildið kóði notandalykils fyrir fyrirtækjatenginguna.';
        }
        field(10077816; "Onboarding Id"; Guid)
        {
            Caption = 'Onboarding Id', Comment = 'is-IS=Auðkenni skráningar';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the onboarding id of the company link.', Comment = 'is-IS=Tilgreinir gildið auðkenni skráningar fyrir fyrirtækjatenginguna.';
        }
        field(10077817; "Created By Run"; Guid)
        {
            Caption = 'Created By Run', Comment = 'is-IS=Stofnað af keyrslu';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the created by run of the company link.', Comment = 'is-IS=Tilgreinir gildið stofnað af keyrslu fyrir fyrirtækjatenginguna.';
        }
        field(10077818; "Owner Verified"; Boolean)
        {
            Caption = 'Owner Verified', Comment = 'is-IS=Eigandi staðfestur';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the owner verified of the company link.', Comment = 'is-IS=Tilgreinir gildið eigandi staðfestur fyrir fyrirtækjatenginguna.';
        }
        field(10077819; "Contact Email"; Text[254])
        {
            Caption = 'Contact Email', Comment = 'is-IS=Netfang tengiliðar';
            DataClassification = EndUserIdentifiableInformation;
            ToolTip = 'Specifies the contact email of the company link.', Comment = 'is-IS=Tilgreinir gildið netfang tengiliðar fyrir fyrirtækjatenginguna.';
        }
        field(10077820; "Adopted"; Boolean)
        {
            Caption = 'Adopted', Comment = 'is-IS=Yfirtekið';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies the adopted of the company link.', Comment = 'is-IS=Tilgreinir gildið yfirtekið fyrir fyrirtækjatenginguna.';
        }
        field(10077821; "Support Requested At"; DateTime)
        {
            Caption = 'Support Requested At', Comment = 'is-IS=Beiðni send til þjónustuvers';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies when a person marked the request to Maventa partner support as sent. Empty when the row is not waiting.', Comment = 'is-IS=Tilgreinir hvenær einstaklingur merkti beiðnina til þjónustuvers samstarfsaðila Maventa sem senda. Autt ef línan bíður ekki.';
        }
        field(10077822; "Support User Email"; Text[254])
        {
            Caption = 'Support User E-Mail', Comment = 'is-IS=Netfang notanda í beiðni';
            DataClassification = EndUserIdentifiableInformation;
            ToolTip = 'Specifies the e-mail of the Maventa user named in the request to partner support.', Comment = 'is-IS=Tilgreinir netfang Maventa-notandans sem nefndur er í beiðninni til þjónustuversins.';
        }
        field(10077823; "Own User Identity"; Boolean)
        {
            Caption = 'Own User Identity', Comment = 'is-IS=Eigin notandaauðkenning';
            DataClassification = SystemMetadata;
            ToolTip = 'Specifies that the company status is read with the key of the user that Maventa support added to the company.', Comment = 'is-IS=Tilgreinir að staða fyrirtækisins sé lesin með lykli notandans sem þjónustuver Maventa bætti við fyrirtækið.';
        }
    }
    keys
    {
        key(PK; "Link Id")
        {
            Clustered = true;
        }
        key(PartnerProvider; "Partner Code", Environment, "Provider Company Id")
        {
            // Not unique: several customers may wait with a blank company id. The insert and update paths keep one link per company id.
        }
    }
}
