namespace Origo.Bifrost.Maventa;

using Origo.Bifrost;

/// <summary>Read Maventa connection, authorization and configured vendor status.</summary>
codeunit 10076405 "Mav Conn Get Impl ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    TableNo = "Message Argument ori";

    trigger OnRun()
    begin
        Perform(Rec);
    end;

    var
        Parts: Codeunit "Maventa Contract Parts ori";
        DescriptionLbl: Label 'Read Maventa connection, authorization and configured vendor status.', Comment = 'is-IS=Lesa Maventa-tengingu, heimild og stöðu tengds hugbúnaðar.';
        CapabilityNextStepLbl: Label 'Assign the customer capability of this type.', Comment = 'is-IS=Úthlutaðu viðskiptavinaheimild fyrir þessa tegund.';
        KeywordsLbl: Label 'Maventa connection, vendor, authorization, link status', Comment = 'is-IS=Maventa-tenging, hugbúnaður, heimild, tengistaða';

    /// <summary>Checks the actual customer capability before secrets or HTTP.</summary>
    procedure IsEnabled(): Boolean
    var
        Setup: Record "Maventa Setup ori";
    begin
        exit(Setup.ReadPermission());
    end;

    /// <summary>Returns the customer connection filter table.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(Database::"Maventa Setup ori");
    end;

    /// <summary>Describes this operation in the current language.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Returns search terms in the current language.</summary>
    procedure GetKeywords(): Text
    begin
        exit(KeywordsLbl);
    end;

    /// <summary>Explains when to select this operation.</summary>
    procedure GetSelectionDescription(): Text
    begin
        exit(DescriptionLbl);
    end;

    /// <summary>Read operations are Outbound; linking is Inbound.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit(Enum::"Msg Direction ori"::Outbound);
    end;

    /// <summary>Executes under Foundation charging and licensing, returning structured errors.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertIsLicensed();
        Argument.AssertVersion1();
        if not IsEnabled() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, DescriptionLbl, '', '', '', CapabilityNextStepLbl);
            exit;
        end;
        if not Codeunit.Run(Codeunit::"Mav Conn Get Impl ori", Argument) then
            Argument.RespondWithLastError();
    end;

    local procedure Perform(var Argument: Record "Message Argument ori")
    var
        Request: JsonObject;
        Result: JsonObject;
        Response: JsonObject;
        ConnectionCode: Code[20];
        ApprovalId: Guid;
    begin
        Request := Argument.GetRequestJson();
        Parts.ValidateRequest(Request, false, ConnectionCode, ApprovalId);
        Result := Parts.ReadConnection(ConnectionCode);
        Response.Add('status', 'Success');
        Response.Add('result', Result);
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Returns the envelope chapter of the runtime contract.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    begin
        exit(Parts.GetEnvelope(false, Envelope));
    end;

    /// <summary>Returns the target chapter of the runtime contract.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(Parts.GetTarget(false, Target));
    end;

    /// <summary>Returns the parameters chapter of the runtime contract.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        exit(Parts.GetParameters(false, Parameters));
    end;

    /// <summary>Returns the response chapter of the runtime contract.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        exit(Parts.GetResponse(false, Response));
    end;

    /// <summary>Returns the errors chapter of the runtime contract.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        exit(Parts.GetErrors(false, Errors));
    end;

    /// <summary>Returns the effect chapter of the runtime contract.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        exit(Parts.GetEffect(false, Effect));
    end;

    /// <summary>Returns the metering chapter of the runtime contract.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(Parts.GetMetering(false, Metering));
    end;

    /// <summary>Returns the related chapter of the runtime contract.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        exit(Parts.GetRelated(false, Related));
    end;

    /// <summary>Returns the workflow chapter of the runtime contract.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        exit(Parts.GetWorkflow(false, Workflow));
    end;

    /// <summary>Returns the examples chapter of the runtime contract.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        exit(Parts.GetExamples(false, Examples));
    end;

    /// <summary>Returns the overview chapter of the runtime contract.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        exit(Parts.GetOverview(false, Overview));
    end;

    /// <summary>Returns the notes chapter of the runtime contract.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        exit(Parts.GetNotes(false, Notes));
    end;
}
