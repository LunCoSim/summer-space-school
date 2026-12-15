package SchoolRoverMission {
    private import ScalarValues::String;
    private import ScalarValues::Boolean;
    attribute def SourceLocator :> String;
    enum def EvidenceSourceRole { Reference; }
    part def EvidenceSource {
        attribute role : EvidenceSourceRole;
        attribute locator : SourceLocator;
    }
    part def RequirementEvidence {
        ref targetRequirement : SysML::RequirementUsage;
        ref part sources : EvidenceSource[0..*];
    }
    constraint def ObservedAcceptance {
        in observed : Boolean;
        observed == true;
    }
    part missionBrief : EvidenceSource {
        attribute role : EvidenceSourceRole = EvidenceSourceRole::Reference;
        attribute locator : SourceLocator = "twin:/sim/rovers/ROVER_MISSION.md";
    }
    part structureTest : EvidenceSource {
        attribute role : EvidenceSourceRole = EvidenceSourceRole::Reference;
        attribute locator : SourceLocator = "twin:/sim/scenarios/tests/lunokhod2_physics.rhai";
    }

    part def Rover {
        part flightComputer;
        part powerDistribution;
        part massMemory;
        part panTiltMast;
        part scienceCameras;
        part hazardCameras;
        part radiationMeter;
        part radio;
    }
    part rover : Rover;
    requirement payloadOperations {
        doc /* The rover shall point its camera mast in pan and tilt, including inverted viewing, through physical joints. Its capture, radiation and RF services shall depend on supplied electrical power. Essential hazard cameras and the OBC shall remain available when the nonessential payload branch is shed. */
        subject rover : Rover;
        require ObservedAcceptance;
    }
    requirement dataRecovery {
        doc /* The rover shall retain data in finite nonvolatile memory during a radio outage, report rejected writes at capacity, and resume delivery after the link recovers. */
        subject rover : Rover;
        require ObservedAcceptance;
    }
    requirement scientificValidity {
        doc /* Radiation outputs shall distinguish prescribed environmental exposure from powered detector readings and expose measurement validity. Instrument assumptions and source provenance shall be explicit. */
        subject rover : Rover;
        require ObservedAcceptance;
    }
    requirement structuralIntegrity {
        doc /* Every rover part shall be mounted to the part that carries it: no two components shall intersect except at a declared mount, the battery case shall stay inside the hull, and mounted parts shall stay attached while the rover settles and drives on flat ground. */
        subject rover : Rover;
        require ObservedAcceptance;
    }
    satisfy payloadOperations by rover;
    satisfy dataRecovery by rover;
    satisfy scientificValidity by rover;
    satisfy structuralIntegrity by rover;
    verification missionSystems {
        subject rover : Rover;
        objective {
            verify payloadOperations;
            verify dataRecovery;
            verify scientificValidity;
        }
    }
    verification structure {
        subject rover : Rover;
        objective {
            verify structuralIntegrity;
        }
    }
    part payloadEvidence : RequirementEvidence {
        ref targetRequirement = payloadOperations;
        ref sources = (missionBrief);
    }
    part dataEvidence : RequirementEvidence {
        ref targetRequirement = dataRecovery;
        ref sources = (missionBrief);
    }
    part structureEvidence : RequirementEvidence {
        ref targetRequirement = structuralIntegrity;
        ref sources = (structureTest);
    }
    part scienceEvidence : RequirementEvidence {
        ref targetRequirement = scientificValidity;
        ref sources = (missionBrief);
    }
}
