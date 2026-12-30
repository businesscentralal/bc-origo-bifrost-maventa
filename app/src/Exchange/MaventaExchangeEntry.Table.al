namespace Origo.Bifrost.Maventa;

/// <summary>Per-company immutable send intent and durable outcome, preserved for reconciliation after an uncertain provider write.</summary>
table 10075928 "Maventa Exchange Entry ori"
{
    Caption = 'Maventa Exchange Entry', Comment = 'is-IS=Maventa-samskiptafærsla';
    DataClassification = SystemMetadata;
    DataPerCompany = true;
    Access = Public;
    Extensible = false;
    LookupPageId = "Maventa Exchange Log ori";
    DrillDownPageId = "Maventa Exchange Log ori";

    fields
    {
        field(10077806; "Entry Id"; Guid)
        {
            Caption = 'Entry Id', Comment = 'is-IS=Auðkenni færslu';
            ToolTip = 'Specifies the recorded entry id of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir auðkenni færslu í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077807; "Connection Code"; Code[20])
        {
            Caption = 'Connection Code', Comment = 'is-IS=Kóði tengingar';
            ToolTip = 'Specifies the recorded connection code of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir kóði tengingar í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077808; "Environment"; Enum "Maventa Environment ori")
        {
            Caption = 'Environment', Comment = 'is-IS=Umhverfi';
            ToolTip = 'Specifies the recorded environment of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir umhverfi í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077809; "Provider Company Id"; Guid)
        {
            Caption = 'Provider Company Id', Comment = 'is-IS=Auðkenni fyrirtækis hjá þjónustuveitanda';
            ToolTip = 'Specifies the recorded provider company id of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir auðkenni fyrirtækis hjá þjónustuveitanda í þessum samskiptum.';
            DataClassification = OrganizationIdentifiableInformation;
            Editable = false;
        }
        field(10077810; "Provider Document Id"; Guid)
        {
            Caption = 'Provider Document Id', Comment = 'is-IS=Auðkenni skjals hjá þjónustuveitanda';
            ToolTip = 'Specifies the recorded provider document id of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir auðkenni skjals hjá þjónustuveitanda í þessum samskiptum.';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(10077811; "Direction"; Text[10])
        {
            Caption = 'Direction', Comment = 'is-IS=Stefna';
            ToolTip = 'Specifies the recorded direction of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir stefna í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077812; "Document Kind"; Text[30])
        {
            Caption = 'Document Kind', Comment = 'is-IS=Tegund skjals';
            ToolTip = 'Specifies the recorded document kind of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir tegund skjals í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077813; "Source Record Id"; RecordId)
        {
            Caption = 'Source Record Id', Comment = 'is-IS=Auðkenni upprunafærslu';
            ToolTip = 'Specifies the recorded source record id of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir auðkenni upprunafærslu í þessum samskiptum.';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(10077814; "Payload SHA256"; Text[64])
        {
            Caption = 'Payload SHA256', Comment = 'is-IS=SHA256-gildi gagna';
            ToolTip = 'Specifies the recorded payload sha256 of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir sha256-gildi gagna í þessum samskiptum.';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(10077815; "Payload"; Blob)
        {
            Caption = 'Payload', Comment = 'is-IS=Gögn';
            ToolTip = 'Specifies the recorded payload of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir gögn í þessum samskiptum.';
            DataClassification = CustomerContent;
        }
        field(10077816; "State"; Enum "Maventa Exchange State ori")
        {
            Caption = 'State', Comment = 'is-IS=Staða';
            ToolTip = 'Specifies the recorded state of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir staða í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077817; "Incoming Document Id"; Guid)
        {
            Caption = 'Incoming Document Id', Comment = 'is-IS=Auðkenni innkomins skjals';
            ToolTip = 'Specifies the recorded incoming document id of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir auðkenni innkomins skjals í þessum samskiptum.';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(10077818; "Last HTTP Status"; Integer)
        {
            Caption = 'Last HTTP Status', Comment = 'is-IS=Síðasta HTTP-staða';
            ToolTip = 'Specifies the recorded last http status of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir síðasta http-staða í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077819; "Error Code"; Text[100])
        {
            Caption = 'Error Code', Comment = 'is-IS=Villukóði';
            ToolTip = 'Specifies the recorded error code of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir villukóði í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077820; "Attempted At"; DateTime)
        {
            Caption = 'Attempted At', Comment = 'is-IS=Tími tilraunar';
            ToolTip = 'Specifies the recorded attempted at of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir tími tilraunar í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077821; "Received At"; DateTime)
        {
            Caption = 'Received At', Comment = 'is-IS=Móttökutími';
            ToolTip = 'Specifies the recorded received at of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir móttökutími í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077822; "External Reference"; Text[100])
        {
            Caption = 'External Reference', Comment = 'is-IS=Ytri tilvísun';
            ToolTip = 'Specifies the recorded external reference of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir ytri tilvísun í þessum samskiptum.';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(10077823; "Acknowledged"; Boolean)
        {
            Caption = 'Acknowledged', Comment = 'is-IS=Staðfest';
            ToolTip = 'Specifies the recorded acknowledged of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir staðfest í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077824; "Approval Id"; Guid)
        {
            Caption = 'Approval Id', Comment = 'is-IS=Auðkenni samþykktar';
            ToolTip = 'Specifies the recorded approval id of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir auðkenni samþykktar í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077825; "Route Snapshot"; Blob)
        {
            Caption = 'Route Snapshot', Comment = 'is-IS=Varðveitt sendingarleið';
            ToolTip = 'Specifies the recorded route snapshot of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir varðveitt sendingarleið í þessum samskiptum.';
            DataClassification = CustomerContent;
        }
        field(10077826; "File Name"; Text[250])
        {
            Caption = 'File Name', Comment = 'is-IS=Skráarheiti';
            ToolTip = 'Specifies the recorded file name of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir skráarheiti í þessum samskiptum.';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(10077827; "Content Type"; Text[100])
        {
            Caption = 'Content Type', Comment = 'is-IS=Tegund efnis';
            ToolTip = 'Specifies the recorded content type of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir tegund efnis í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077828; "Request Id"; Guid)
        {
            Caption = 'Request Id', Comment = 'is-IS=Auðkenni beiðni';
            ToolTip = 'Specifies the recorded request id of this exchange.', Comment = 'is-IS=Tilgreinir skráð gildi fyrir auðkenni beiðni í þessum samskiptum.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077829; "Refusal Reason"; Text[250])
        {
            Caption = 'Refusal Reason', Comment = 'is-IS=Ástæða höfnunar';
            ToolTip = 'Specifies the cleaned reason Maventa gave for refusing to mark the invoice as handled.', Comment = 'is-IS=Tilgreinir hreinsaða ástæðu sem Maventa gaf fyrir að hafna því að merkja reikninginn sem afgreiddan.';
            DataClassification = CustomerContent;
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Entry Id")
        {
            Clustered = true;
        }
        key(Source; "Connection Code", "Source Record Id") { }
        key(Approval; "Approval Id") { }
    }
}
