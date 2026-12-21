namespace Origo.Bifrost.Maventa;

/// <summary>Per-company receive cursor and serialization row of one connection stream. Completed Through moves only after every page of a window succeeded.</summary>
table 10075929 "Maventa Poll Cursor ori"
{
    Caption = 'Maventa Poll Cursor', Comment = 'is-IS=Maventa-sóknarbendill';
    DataClassification = SystemMetadata;
    DataPerCompany = true;
    Access = Public;
    Extensible = false;

    fields
    {
        field(10077806; "Connection Code"; Code[20])
        {
            Caption = 'Connection Code', Comment = 'is-IS=Kóði tengingar';
            ToolTip = 'Specifies the connection this cursor belongs to.', Comment = 'is-IS=Tilgreinir tenginguna sem þessi bendill tilheyrir.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077807; "Stream"; Code[20])
        {
            Caption = 'Stream', Comment = 'is-IS=Straumur';
            ToolTip = 'Specifies the receive stream. WINDOW is the time-window stream; explicit invoice id runs never move it.', Comment = 'is-IS=Tilgreinir móttökustrauminn. WINDOW er tímaglugginn; keyrslur með tilgreind reikningsauðkenni hreyfa hann aldrei.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077808; "Completed Through"; DateTime)
        {
            Caption = 'Completed Through', Comment = 'is-IS=Lokið til';
            ToolTip = 'Specifies the UTC end of the last window whose pages were all imported.', Comment = 'is-IS=Tilgreinir UTC-lok síðasta glugga þar sem allar síður voru fluttar inn.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077809; "Window End"; DateTime)
        {
            Caption = 'Window End', Comment = 'is-IS=Lok glugga';
            ToolTip = 'Specifies the frozen UTC end of the window being received.', Comment = 'is-IS=Tilgreinir frysta UTC-endamörk gluggans sem er verið að sækja.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077810; "Next Page"; Integer)
        {
            Caption = 'Next Page', Comment = 'is-IS=Næsta síða';
            ToolTip = 'Specifies the next provider page of the window in progress, or 0 when none.', Comment = 'is-IS=Tilgreinir næstu síðu gluggans sem er í vinnslu hjá þjónustuveitanda, eða 0 ef engin.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077811; "Lease Owner"; Guid)
        {
            Caption = 'Lease Owner', Comment = 'is-IS=Handhafi leigu';
            ToolTip = 'Specifies the approval that currently runs this stream.', Comment = 'is-IS=Tilgreinir samþykktina sem keyrir þennan straum núna.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
        field(10077812; "Lease Until"; DateTime)
        {
            Caption = 'Lease Until', Comment = 'is-IS=Leiga til';
            ToolTip = 'Specifies when the current run is considered abandoned.', Comment = 'is-IS=Tilgreinir hvenær núverandi keyrsla telst yfirgefin.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Connection Code", "Stream")
        {
            Clustered = true;
        }
    }
}
