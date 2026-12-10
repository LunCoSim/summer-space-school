// Student UI semantics and native geometric outage, through the production scene.
const E="/Traverse/Rover/Electrical";
const SCREEN="/Traverse/TeachingScreen";
fn simulation_dependencies(me,ctx) {
    #{modelica_entities:[find_path_in_stage(me, E)],entity_reads:[find_path_in_stage(me, "/Traverse/Rover/MastYawJoint"),find_path_in_stage(me, SCREEN+"/Body"),find_path_in_stage(me, "/Traverse/Rover/HullSkin"),find_path_in_stage(me, "/Traverse/Rover/FrontBlanket"),find_path_in_stage(me, "/Traverse/Rover/RearBlanket")],entity_writes:[find_path_in_stage(me, SCREEN)],query_reads:["QueryUsdPrim","QueryPhysicsState"],required_inputs:[]}
}
fn action(name){emit("runtime.ui.action",#{action:"school."+name,parameters:#{}});}
fn on_start(me,ctx){this.e=find_path_in_stage(me, E);this.phase=-5;this.initial_generation=();this.t=0.0;this.done=false;this.checks=photo_policy_checks();this.results=[];this.mast_peak=0.0;}
fn check(v,text){t_true(v,text)}
fn screen_state(me, on) {
    let body = find_path_in_stage(me, SCREEN + "/Body");
    let physics = query("QueryPhysicsState", #{id:body});
    let hidden = get(body, "Visibility").to_string().contains("Hidden");
    physics.collider_present && physics.collider_disabled == !on &&
        get(body, "LinkOcclusion.enabled") == on && hidden == !on
}
fn hull_state(me, open) {
    for name in ["HullSkin", "FrontBlanket", "RearBlanket"] {
        if get(find_path_in_stage(me, "/Traverse/Rover/" + name), "Visibility").to_string().contains("Hidden") != open {
            return false;
        }
    }
    true
}
fn screen_generation() {
    let prim = query("QueryUsdPrim", #{path:SCREEN});
    if prim.stage_generation == () { throw "The screen has no admitted stage generation"; }
    #{stage:prim.stage_generation, document:prim.document_generation}
}
fn on_tick(me,ctx){
    if this.done{return;}this.t+=dt();let e=this.e;
    if this.initial_generation == () {
        this.initial_generation = screen_generation();
        this.checks.push(check(screen_state(me, false) && hull_state(me, false),
            "first simulation tick has a closed hull and a hidden screen with no contact or radio participation"));
        action("engineering");
    }
    if this.phase==-2 {this.mast_peak=max(this.mast_peak,get(e,"mast_power_w"));}
    if this.phase==-5 && this.t>4.0 {
        this.checks.push(check(get(e,"science_power_w")==0.0 && get(e,"hazard_power_w")>5.9,"off science cameras draw zero while enabled hazards draw solved power"));
        this.checks.push(check(hull_state(me, true) && screen_generation() == this.initial_generation,
            "cutaway hides all three hull parts without editing USD"));
        action("engineering");action("hazards");this.phase=-4;this.t=0.0;
    }else if this.phase==-4 && this.t>1.0 {
        this.checks.push(check(get(e,"hazard_bps")==0.0 && get(e,"hazard_power_w")==0.0,"hazard switch stops both acquisition and electrical demand"));
        this.checks.push(check(hull_state(me, false) && screen_generation() == this.initial_generation,
            "closing the cutaway restores the authored hull and preserves generation"));
        action("hazards");this.phase=-3;this.t=0.0;
    }else if this.phase==-3 && this.t>4.0 {
        this.checks.push(check(get(e,"hazard_bps")==1000000.0 && get(e,"hazard_power_w")>5.9,"hazard switch restores powered acquisition"));
        action("pan_left");this.phase=-2;this.t=0.0;
    }else if this.phase==-2 && this.t>4.0 {
        this.checks.push(check(this.mast_peak>8.0 && get(e,"mast_power_w")<0.6,"mast electrical demand rises during slew and returns to controller standby"));
        this.checks.push(check(get(e,"science_bps")==0.0 && abs(get(e,"camera_pan_rad")-PI()/6.0)<0.02,"mast slews while science acquisition is idle"));
        this.checks.push(check(abs(get(find_path_in_stage(me, "/Traverse/Rover/MastYawJoint"),"angle")-PI()/6.0)<0.12,"idle mast action reaches the native physical joint"));
        this.held_pan=get(e,"camera_pan_rad");action("payload");action("pan_left");this.phase=-1;this.t=0.0;
    }else if this.phase==-1 && this.t>3.0 {
        this.checks.push(check(abs(get(e,"camera_pan_rad")-this.held_pan)<0.02,"payload-off mast retains position despite a new request"));
        action("payload");action("home");this.phase=0;this.t=0.0;
    }else if this.phase==0 && this.t>4.0 {
        this.checks.push(check(abs(get(e,"camera_pan_rad"))<0.02,"home returns the idle mast after payload power is restored"));
        this.checks.push(check(get(e,"link_connected")>0.99 && get(e,"link_capacity_bps")>1.0e6,"workshop begins with a real clear base link"));
        this.checks.push(check(get(e,"science_bps")==0.0 && get(e,"obc_power_w")>19.0,"idle science and powered OBC match the entry mode"));
        action("science");action("transmit");this.phase=1;this.t=0.0;
    }else if this.phase==1 && this.t>4.0 {
        this.checks.push(check(get(e,"science_bps")==4000000.0 && get(e,"link_capacity_bps")==0.0,"Observe and radio-quiet actions command actual models"));
        this.checks.push(check(get(e,"science_power_w")>7.9,"on science cameras draw their declared electrical load"));
        this.checks.push(check(get(e,"link_connected")>0.99,"radio quiet does not falsify geometric visibility"));
        this.checks.push(check(get(e,"stored_gb")>0.001 && get(e,"collected_mb")>1.0,"quiet observations collect retained data"));
        this.checks.push(check(abs(get(e,"collected_mb")-get(e,"delivered_mb")-get(e,"stored_gb")*1000.0)<0.01,"accepted data equals delivered plus retained MB"));
        action("payload");this.phase=2;this.t=0.0;
    }else if this.phase==2 && this.t>3.0 {
        this.checks.push(check(get(e,"science_bps")==0.0 && get(e,"radiation_valid")==0.0,"payload action removes acquisition and measurement validity"));
        this.checks.push(check(get(e,"hazard_bps")>0.0 && get(e,"obc_power_w")>19.0,"essential OBC and hazard services survive"));
        action("payload");action("transmit");action("screen");
        // Move the authored opaque prop across the live rover-to-base sight line.
        cmd("MoveEntity",#{entity_id:find_path_in_stage(me, SCREEN),translation:[-381.0,-1916.4,-381.0]});
        this.phase=3;this.t=0.0;
    }else if this.phase==3 && this.t>4.0 {
        this.checks.push(check(screen_state(me, true) && screen_generation() == this.initial_generation,
            "deploying the screen enables the same visual, contact and radio blocker without an edit"));
        this.checks.push(check(get(e,"link_connected")<0.01 && get(e,"link_capacity_bps")<1.0,"native screen occlusion removes actual radio service"));
        this.checks.push(check(get(e,"stored_gb")>0.0 && abs(get(e,"collected_mb")-get(e,"delivered_mb")-get(e,"stored_gb")*1000.0)<0.01,"occluded observations remain onboard and conserve the data ledger: stored="+get(e,"stored_gb")+" GB"));
        action("screen");
        action("science");this.phase=4;this.t=0.0;
    }
    if this.phase==4 && this.t>5.0 {
        this.checks.push(check(screen_state(me, false) && screen_generation() == this.initial_generation,
            "retracting the screen removes contact and radio participation and restores authored visibility"));
        this.checks.push(check(get(e,"link_connected")>0.99 && get(e,"link_capacity_bps")>1.0e6,"retracting the screen across the same sight line restores native link capacity"));
        this.checks.push(check(get(e,"stored_gb")<0.0001 && get(e,"delivered_mb")>1.0,"restored service drains retained data"));
        action("trial_start");action("science");action("trial_finish");this.phase=5;this.t=0.0;
    }else if this.phase==5 && this.t>2.0 {
        this.checks.push(check(this.results.len()==0,"finish rejects a run before 20 MB delivery"));
        action("trial_start");this.phase=6;this.t=0.0;
    }else if this.phase==6 && this.t>35.0 {
        action("trial_finish");this.phase=7;this.t=0.0;
    }else if this.phase==7 && this.t>2.0 {
        this.checks.push(check(this.results.len()==1 && this.results[0].delivered_mb>=20.0,"first result survives in the comparison card"));
        action("trial_start");action("science");this.phase=8;this.t=0.0;
    }else if this.phase==8 && this.t>36.0 {
        action("trial_finish");this.phase=9;this.t=0.0;
    }else if this.phase==9 && this.t>2.0 {
        this.checks.push(check(this.results.len()==2 && this.results[0].attempt==1 && this.results[1].attempt==2,"two attempts retain comparable outcome rows"));
        this.checks.push(check(get(e,"science_bps")==0.0 && get(e,"link_capacity_bps")>0.0,"finish leaves acquisition stopped and downlink available"));
        this.done=true;report_verdict(this.checks,"ROVER WORKSHOP","ROVER_WORKSHOP");
    }
}

fn on_event(me,evt,ctx){if evt.name=="school.workshop.result" {this.results.push(evt.value);}}

fn photo_policy_checks() {
    let checks=[];
    let facts=#{powered:true,unobstructed:true,target:[0.0,0.0,0.0],position:[0.0,0.0,20.0],forward:[0.0,0.0,-1.0],previous:[]};
    let wide=school_photo_survey::assess(facts);
    checks.push(t_true(wide.ok && wide.role=="wide context","survey accepts a powered, framed wide image"));
    facts.powered=false;checks.push(t_true(!school_photo_survey::assess(facts).ok,"survey rejects unpowered acquisition"));facts.powered=true;
    facts.unobstructed=false;checks.push(t_true(!school_photo_survey::assess(facts).ok,"survey rejects an occluded target"));facts.unobstructed=true;
    facts.forward=[1.0,0.0,0.0];checks.push(t_true(!school_photo_survey::assess(facts).ok,"survey rejects a target outside the centre framing cone"));facts.forward=[0.0,0.0,-1.0];
    facts.previous=[wide];checks.push(t_true(!school_photo_survey::assess(facts).ok,"repeated pose cannot complete another photograph"));
    facts.position=[8.0,0.0,6.0];facts.forward=[-0.8,0.0,-0.6];let close=school_photo_survey::assess(facts);
    checks.push(t_true(close.ok && close.role=="close detail","second side supplies a close detail with sufficient baseline"));
    facts.previous.push(close);facts.position=[-12.0,0.0,0.0];facts.forward=[1.0,0.0,0.0];
    checks.push(t_true(school_photo_survey::assess(facts).ok,"third side completes the multi-angle geometry"));
    let route=query("QueryUsdPrim",#{path:"/Traverse/Route/W0",attrs:["lunco:billboard"]});
    checks.push(t_true(route.attrs["lunco:billboard"]==true,"waypoint labels remain enabled in the composed workshop"));
    checks
}
