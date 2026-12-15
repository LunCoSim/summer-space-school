// Integrated payload gate: native gimbals, powered instruments, storage and recovery.
const ROOT = "/RoverMissionTest/Rover";
fn simulation_dependencies(me, ctx) {
    #{modelica_entities:[find_path(ROOT),find_path(ROOT+"/Electrical")],
      entity_reads:[find_path(ROOT+"/MastYawJoint"),find_path(ROOT+"/MastTiltJoint")],
      entity_writes:[],query_reads:[],required_inputs:[]}
}
fn write(network, values) {
    let result=cmd("SetPorts",#{target:network,writes:values});
    if !result.ok {throw("Payload stimulus rejected: "+result);}
}
fn on_start(me,ctx) {
    this.network=find_path(ROOT+"/Electrical");this.elapsed=0.0;this.phase=0;
    this.done=false;this.failures=[];this.dose=0.0;this.stored=0.0;this.angle=0.0;
}
fn check(value,text) { t_true(value,text) }
fn on_tick(me,ctx) {
    if this.done {return;}this.elapsed+=dt();
    let e=this.network;
    if this.phase==0 && this.elapsed>4.0 {
        this.failures.push(check(get(e,"obc_power_w")>19.0,"OBC processing draws solved electrical power"));
        this.failures.push(check(get(e,"payload_bus_v")>20.0,"EPS supplies a voltage-qualified payload branch"));
        this.failures.push(check(get(e,"science_bps")==4000000.0 && get(e,"hazard_bps")==1000000.0,"powered cameras produce configured traffic"));
        this.failures.push(check(get(e,"radiation_valid")>0.99 && get(e,"radiation_uGy_h")>5.0,"dosimeter responds to the prescribed environment"));
        this.failures.push(check(get(e,"stored_gb")>0.00199 && get(e,"rejected_bps")>0.0,"finite memory fills and reports rejected science"));
        this.failures.push(check(get(e,"equipment_temperature_k")>290.0,"equipment thermal state is finite and physical"));
        write(e,[["pan_command_rad",0.6],["tilt_command_rad",3.0]]);
        this.phase=1;this.elapsed=0.0;
    } else if this.phase==1 && this.elapsed>12.0 {
        this.failures.push(check(abs(get(e,"camera_pan_rad")-0.6)<0.02 && abs(get(e,"camera_tilt_rad")-3.0)<0.02,"rate-limited controller reaches pan and inverted tilt"));
        let yaw=get(find_path(ROOT+"/MastYawJoint"),"angle");
        let tilt=get(find_path(ROOT+"/MastTiltJoint"),"angle");
        this.failures.push(check(abs(yaw-0.6)<0.12 && abs(tilt-3.0)<0.12,"native joint angles follow the camera commands"));
        this.dose=get(e,"radiation_dose_uGy");this.stored=get(e,"stored_gb");this.angle=get(e,"camera_tilt_rad");
        write(e,[["payload_request",0.0],["tilt_command_rad",0.0]]);
        this.phase=2;this.elapsed=0.0;
    } else if this.phase==2 && this.elapsed>3.0 {
        this.failures.push(check(get(e,"science_bps")==0.0 && get(e,"radiation_valid")==0.0,"payload shutdown removes camera traffic and invalidates radiation readings"));
        this.failures.push(check(get(e,"hazard_bps")==1000000.0 && get(e,"obc_power_w")>19.0,"essential hazard cameras and OBC survive payload shedding"));
        this.failures.push(check(abs(get(e,"radiation_dose_uGy")-this.dose)<0.0001,"unpowered dosimeter does not invent measured dose"));
        this.failures.push(check(abs(get(e,"camera_tilt_rad")-this.angle)<0.02,"unpowered mast holds its target state"));
        this.failures.push(check(get(e,"stored_gb")>=this.stored-1.0e-8,"stored data survives payload shedding"));
        write(e,[["payload_request",1.0],["link_connected",1.0],["link_range_m",100.0]]);
        this.phase=3;this.elapsed=0.0;
    } else if this.phase==3 && this.elapsed>12.0 {
        this.failures.push(check(get(e,"radiation_valid")>0.99 && get(e,"science_bps")>0.0,"payload restarts after restored power"));
        this.failures.push(check(get(e,"link_capacity_bps")>5000000.0 && get(e,"downlink_bps")>0.0,"powered RF budget services the recorder"));
        this.failures.push(check(get(e,"stored_gb")<0.0001 && get(e,"rejected_bps")<1.0,"link restoration drains finite storage"));
        this.failures.push(check(abs(get(find_path(ROOT+"/MastTiltJoint"),"angle"))<0.12,"native camera returns upright after recovery"));
        // The held pan key's port: a 2 s hold moves the target by about 0.7 rad.
        write(find_path(ROOT),[["mast_pan_jog",1.0]]);
        this.phase=4;this.elapsed=0.0;
    } else if this.phase==4 && this.elapsed>2.0 {
        write(find_path(ROOT),[["mast_pan_jog",0.0]]);
        this.phase=5;this.elapsed=0.0;
    } else if this.phase==5 && this.elapsed>6.0 {
        let target=get(e,"camera_pan_target_rad");
        this.failures.push(check(get(e,"pan_command_rad")==0.6 && target>1.1 && target<1.5,"a held pan jog moves the mast target from the commanded angle"));
        this.failures.push(check(abs(get(e,"camera_pan_rad")-target)<0.02,"the mast settles on the jogged target after release instead of returning"));
        this.done=true;report_verdict(this.failures,"ROVER MISSION SYSTEMS","ROVER_MISSION_SYSTEMS");
    }
}
