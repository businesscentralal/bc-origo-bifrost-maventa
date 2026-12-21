namespace Origo.Bifrost.Maventa;

using Microsoft.eServices.EDocument;

/// <summary>Links an Incoming Document to the Maventa document it was created from.</summary>
tableextension 10075968 "Maventa Incoming Link ori" extends "Incoming Document"
{
    fields
    {
        field(10077806; "Maventa Document Id ori"; Guid)
        {
            Caption = 'Maventa Document Id', Comment = 'is-IS=Auðkenni Maventa-skjals';
            ToolTip = 'Specifies the Maventa document this incoming document was created from.', Comment = 'is-IS=Tilgreinir Maventa-skjalið sem þetta innkomna skjal var búið til úr.';
            DataClassification = CustomerContent;
            Editable = false;
        }
        field(10077807; "Maventa Company Id ori"; Guid)
        {
            Caption = 'Maventa Company Id', Comment = 'is-IS=Auðkenni Maventa-fyrirtækis';
            ToolTip = 'Specifies the Maventa company that received the document.', Comment = 'is-IS=Tilgreinir Maventa-fyrirtækið sem tók við skjalinu.';
            DataClassification = OrganizationIdentifiableInformation;
            Editable = false;
        }
        field(10077808; "Maventa Environment ori"; Enum "Maventa Environment ori")
        {
            Caption = 'Maventa Environment', Comment = 'is-IS=Maventa-umhverfi';
            ToolTip = 'Specifies the Maventa environment of the document.', Comment = 'is-IS=Tilgreinir Maventa-umhverfi skjalsins.';
            DataClassification = SystemMetadata;
            Editable = false;
        }
    }
}
