// Classroom mission policy. Continuous equipment behavior stays in Modelica.
const ROOT = "/Traverse/Rover";
const HUD = "school-workshop";
const SCREEN = "/Traverse/TeachingScreen";
fn hull_parts(me) {
    let parts = [];
    for name in ["HullSkin", "FrontBlanket", "RearBlanket"] {
        parts.push(find_path_in_stage(me, ROOT + "/" + name));
    }
    parts
}
fn simulation_dependencies(me,ctx) {
    let targets = hull_parts(me);
    targets.push(find_path_in_stage(me, SCREEN));
    targets.push(find_path_in_stage(me, SCREEN + "/Body"));
    #{modelica_entities:[find_path_in_stage(me, ROOT),find_path_in_stage(me, ROOT+"/Electrical")],
      entity_reads:[find_path_in_stage(me, ROOT),find_path_in_stage(me, ROOT+"/MastPan/MastTilt/StereoLeft"),find_path_in_stage(me, ROOT+"/MastPan/MastTilt/StereoRight"),find_path_in_stage(me, ROOT+"/HazCamFrontL/View"),find_path_in_stage(me, ROOT+"/HazCamRearL/View"),find_path_in_stage(me, "/Traverse/SurveyTarget")],
      entity_writes:targets,query_reads:["Raycast","TerrainRaycast","QueryUsdPrim"],required_inputs:[]}
}
fn checked(result) { if !result.ok { throw "Workshop command rejected: "+result; } result }
fn write(e, values) { checked(cmd("SetPorts",#{target:e,writes:values})); }
fn show_feed(me,path,label) {
    if !is_unattended() { checked(cmd("SetCameraFeed",#{source:find_path_in_stage(me, ROOT+path),label:label})); }
}
// The mast's authored travel limits bound the button steps; the mast model
// applies the same parameters to held keys.
fn mast_limits() {
    let names=["parameters:pan_limit_rad","parameters:tilt_limit_rad"];
    let record=query("QueryUsdPrim",#{path:ROOT+"/MastDrive",attrs:names});
    if record==() || record.attrs==() {throw "Workshop mast "+ROOT+"/MastDrive is missing";}
    for name in names {
        let value=record.attrs[name];
        if type_of(value)!="f64" || value<=0.0 {throw "Workshop mast requires a positive authored "+name;}
    }
    #{pan:record.attrs[names[0]],tilt:record.attrs[names[1]]}
}
fn on_start(me,ctx) {
    this.e=find_path_in_stage(me, ROOT+"/Electrical"); this.rover=find_path_in_stage(me, ROOT);
    this.mast_limit=mast_limits();
    this.hull = hull_parts(me);
    this.screen_root = find_path_in_stage(me, SCREEN);
    this.screen_body = find_path_in_stage(me, SCREEN + "/Body");
    cutaway(this.hull, false);
    screen(this.screen_root, this.screen_body, false);
    this.pan=get(this.e,"pan_command_rad");this.tilt=get(this.e,"tilt_command_rad");this.observe=get(this.e,"science_request")>0.5;this.hazards=get(this.e,"hazard_request")>0.5;this.transmit=get(this.e,"transmit_request")>0.5;this.payload=get(this.e,"payload_request")>0.5;this.exposure=false;this.cutaway=false;this.screen=false;
    this.hud_groups=load_hud_groups();
    this.settings_open=false;show_settings(false);
    this.photos=[];this.photo_pending=();this.photo_sequence=0;this.photo_complete=false;
    this.attempt=0;this.running=false;this.scores=[];this.intro=0;this.last_sec=-1;
    hud_perspectives(HUD,["sandbox_view"]);
    if !is_unattended(){checked(cmd("SetGuidedHudLayout",#{hud:"school-telemetry",width:460.0,text_scale:1.1,draggable:false}));}
    hint(HUD,"PHOTO SURVEY: photograph the marked boulder from three sides. Start with an 18–30 m context image, then a 6–12 m detail. Move ≥5 m and ≥35° around the target between images. Aim the mast by holding "+input_hint("auxiliary_1")+"/"+input_hint("auxiliary_2")+" (tilt) and "+input_hint("auxiliary_3")+"/"+input_hint("auxiliary_4")+" (pan).");
    photo_progress(this);
    if !is_unattended() {
        checked(guided_hud_actions(HUD,"rover_workshop","action",[#{id:"intro",label:"3-minute demonstration: next step",enabled:true}]));
        checked(possess(this.rover));
        checked(cmd("SetUserCamera",#{name:"/Traverse/WorkshopView"}));
        show_feed(me,"/MastPan/MastTilt/StereoLeft","MAST · rendered live view");
    }
    this.task=forever(seq([once(|m| {let next=sample(m,this);for k in next.keys(){this[k]=next[k];}}),wait(0.5)]));
}
fn visibility(target, value) {
    #{target:target, writes:[#{property:"visibility", value:value}]}
}
fn cutaway(parts, on) {
    let batches = [];
    for part in parts {
        batches.push(visibility(part, if on { #{Bool:#{value:false}} } else { "Clear" }));
    }
    checked(cmd("SetSceneView", #{batches:batches}));
}
fn next_intro(state) {
    state.intro=(state.intro%4)+1;
    if state.intro==1 {
        hint(HUD,"1 / 4 · Identify the mast, hazard cameras, solar deck and base. Open Systems cutaway: battery + solar → EPS → OBC → equipment.");
        show_feed(state.rover,"/MastPan/MastTilt/StereoLeft","MAST · rendered live view");
    } else if state.intro==2 {
        state.observe=true;state.transmit=false;state.payload=true;
        write(state.e,[["science_request",1.0],["payload_request",1.0],["transmit_request",0.0]]);
        hint(HUD,"2 / 4 · Observe with radio quiet. Pan, tilt and invert the mast (or hold "+input_hint("auxiliary_1")+"/"+input_hint("auxiliary_2")+" tilt, "+input_hint("auxiliary_3")+"/"+input_hint("auxiliary_4")+" pan). Watch accepted and stored MB rise; switching on science costs watts.");
    } else if state.intro==3 {
        screen(state.screen_root, state.screen_body, true);state.screen=true;
        state.transmit=true;write(state.e,[["transmit_request",1.0]]);
        hint(HUD,"3 / 4 · Drive north behind the teaching screen (z > -367 m). BASE OCCLUDED comes from the real sight-line solver. Data stays onboard. Drive back around its edge.");
    } else {
        state.transmit=true;write(state.e,[["transmit_request",1.0]]);
        hint(HUD,"4 / 4 · With the base back in sight, stored MB drain and delivered MB rise. Now make two attempts: change one choice and explain the result.");
    }
    state
}
fn on_event(me,evt,ctx) {
    if (evt.name=="camera.image.saved" || evt.name=="camera.image.failed") && this.photo_pending!=() {
        let pending=this.photo_pending;
        if evt.value.request!=pending.request || evt.source!=pending.source {return;}
        this.photo_pending=();
        if evt.name=="camera.image.failed" {notify_kind("Photo could not be saved: "+evt.value.error,"error");return;}
        let evidence=pending.evidence;evidence.path=evt.value.path;this.photos.push(evidence);
        emit("school.photo.accepted",#{count:this.photos.len(),role:evidence.role,path:evidence.path});
        photo_progress(this);return;
    }
    if evt.name!="runtime.ui.action" && evt.name!="school.workshop.action" {return;}
    let a=evt.value.action;
    if a==() || !a.starts_with("school.") {return;}
    let e=this.e;
    if a=="school.photo" {let state=take_survey_photo(me,this);for k in state.keys(){this[k]=state[k];}return;}
    if a=="school.photo_finish" {let state=finish_survey(this);for k in state.keys(){this[k]=state[k];}return;}
    if a=="school.view_home" {if !is_unattended(){checked(cmd("SetUserCamera",#{name:"/Traverse/WorkshopView"}));}}
    if a=="school.view_follow" {if !is_unattended(){checked(cmd("SetUserCamera",#{name:"/Traverse/Avatar"}));checked(follow(this.rover));}}
    if a=="school.drive" {checked(possess(this.rover));}
    if a=="school.science" {this.observe=get(e,"science_request")<0.5;write(e,[["science_request",if this.observe{1.0}else{0.0}]]);}
    if a=="school.hazards" {this.hazards=get(e,"hazard_request")<0.5;write(e,[["hazard_request",if this.hazards{1.0}else{0.0}]]);}
    if a=="school.transmit" {this.transmit=get(e,"transmit_request")<0.5;write(e,[["transmit_request",if this.transmit{1.0}else{0.0}]]);}
    if a=="school.payload" {this.payload=get(e,"payload_request")<0.5;write(e,[["payload_request",if this.payload{1.0}else{0.0}]]);}
    // Held I/K/J/L keys add an offset to the commanded angles inside the mast
    // model. Buttons step or set the effective target, so they subtract it.
    this.pan=get(e,"pan_command_rad");this.tilt=get(e,"tilt_command_rad");
    let pan_target=get(e,"camera_pan_target_rad");let tilt_target=get(e,"camera_tilt_target_rad");
    let pan_offset=pan_target-this.pan;let tilt_offset=tilt_target-this.tilt;
    let pan_limit=this.mast_limit.pan;let tilt_limit=this.mast_limit.tilt;
    if a=="school.pan_left" {this.pan=min(pan_limit,pan_target+PI()/6.0)-pan_offset;}
    if a=="school.pan_right" {this.pan=max(-pan_limit,pan_target-PI()/6.0)-pan_offset;}
    if a=="school.tilt_up" {this.tilt=min(tilt_limit,tilt_target+PI()/6.0)-tilt_offset;}
    if a=="school.tilt_down" {this.tilt=max(-tilt_limit,tilt_target-PI()/6.0)-tilt_offset;}
    if a=="school.invert" {this.tilt=min(tilt_limit,PI())-tilt_offset;}
    if a=="school.home" {this.pan=-pan_offset;this.tilt=-tilt_offset;}
    if a=="school.stereo" {show_stereo(me);}
    if a=="school.new_view" {if !is_unattended(){checked(cmd("CreateCameraFeed",#{}));}}
    if a=="school.hud_settings" {
        // The settings page lives in the mission panel, so opening it also shows the panel.
        if get_twin_setting("ui.school_controls")==false {set_twin_setting("ui.school_controls",true);this.settings_open=true;} else {this.settings_open=!this.settings_open;}
        show_settings(this.settings_open);
    }
    if a=="school.hud_settings_done" {this.settings_open=false;show_settings(false);}
    if a.starts_with("school.hud_group_") {let group=a.sub_string(17);if this.hud_groups[group]==(){notify_kind("Unknown HUD group: "+group,"warn");return;}this.hud_groups[group]=!this.hud_groups[group];set_twin_setting("ui.school_hud_group_"+group,this.hud_groups[group]);telemetry(this);}
    if a=="school.hud_controls" {let show=get_twin_setting("ui.school_controls");set_twin_setting("ui.school_controls",show==false);this.settings_open=false;show_settings(false);}
    if a=="school.feed_mast" {show_feed(me,"/MastPan/MastTilt/StereoLeft","MAST · rendered live view");}
    if a=="school.feed_front" {show_feed(me,"/HazCamFrontL/View","FRONT HAZARD · rendered live view");}
    if a=="school.feed_rear" {show_feed(me,"/HazCamRearL/View","REAR HAZARD · rendered live view");}
    if a=="school.feed_close" {if !is_unattended(){for view in cmd_data("InspectCameraFeeds",#{}).views {checked(cmd("RemoveCameraFeed",#{feed:view.feed}));}}}
    if a=="school.engineering" {cutaway(this.hull, !this.cutaway);this.cutaway=!this.cutaway;}
    if a=="school.screen" {screen(this.screen_root, this.screen_body, !this.screen);this.screen=!this.screen;}
    if a=="school.radiation" {this.exposure=!this.exposure;write(e,[["environment_dose_uGy_h",if this.exposure{100.0}else{10.0}]]);}
    if a=="school.intro" {let s=next_intro(this);for k in s.keys(){this[k]=s[k];}}
    if a=="school.trial_start" {
        if this.running {notify_kind("Finish this attempt first.","warn");return;}
        if this.attempt>=2 {notify_kind("Both attempts are complete. Reopen the workshop scene for a new group.","info");return;}
        if get(e,"stored_gb")>0.0001 {notify_kind("Transmit the retained buffer before beginning a comparable attempt (below 0.1 MB).","warn");return;}
        this.attempt+=1;this.running=true;this.t0=elapsed_seconds();this.base_collected=get(e,"collected_mb");this.base_delivered=get(e,"delivered_mb");this.base_rejected=get(e,"rejected_mb");this.base_soc=get(e,"soc");this.observed=false;
        hint(HUD,"ATTEMPT "+this.attempt+" · Collect and deliver 20 MB. Choose when to observe and transmit; keep the base in sight or store through the outage.");
    } if a=="school.trial_finish" {
        if !this.running {notify_kind("Begin an attempt first.","warn");return;}
        let delivered=get(e,"delivered_mb")-this.base_delivered;
        if delivered<20.0 || !this.observed {notify_kind("Finish requires an observation and 20 MB delivered during this attempt.","warn");return;}
        let score=#{attempt:this.attempt,seconds:elapsed_seconds()-this.t0,accepted_mb:get(e,"collected_mb")-this.base_collected,delivered_mb:delivered,lost_mb:get(e,"rejected_mb")-this.base_rejected,battery_drop_pp:(this.base_soc-get(e,"soc"))*100.0};
        this.scores.push(score);this.running=false;this.observe=false;this.transmit=true;
        write(e,[["science_request",0.0],["transmit_request",1.0]]);
        emit("school.workshop.result",score);
        let lines=[];for s in this.scores {lines.push(#{text:"Attempt "+s.attempt+": "+round(s.seconds)+" s · delivered "+round(s.delivered_mb)+" MB · lost "+round(s.lost_mb)+" MB · battery Δ "+(round(s.battery_drop_pp*1000.0)/1000.0)+" pp",state:"complete"});}
        objectives_hud(HUD,lines);
        hint(HUD,if this.attempt==1{"Attempt 1 saved. Drain the buffer, change ONE choice, and begin attempt 2."}else{"Compare time, delivered data, lost data and battery change. Explain the cause; report the different starting battery states."});
    }
    if a=="school.pan_left" || a=="school.pan_right" || a=="school.tilt_up" || a=="school.tilt_down" || a=="school.invert" || a=="school.home" {
        write(e,[["pan_command_rad",this.pan],["tilt_command_rad",this.tilt]]);
        if get(e,"payload_permit")<0.5 {notify_kind("Mast target queued. Restore Payload power to move the camera.","warn");}
    }
    telemetry(this);
}
fn sample(me,state) {
    telemetry(state);
    if !state.running {return state;}
    if get(state.e,"science_bps")>0.0 {state.observed=true;}
    let seconds=(elapsed_seconds()-state.t0).to_int();
    if seconds==state.last_sec {return state;}state.last_sec=seconds;
    let delivered=get(state.e,"delivered_mb")-state.base_delivered;
    let lost=get(state.e,"rejected_mb")-state.base_rejected;
    hint(HUD,"ATTEMPT "+state.attempt+" · "+seconds+" s · delivered "+round(delivered)+" / 20 MB · lost "+round(lost)+" MB · Finish when ready.");
    state
}
fn on_stop(me,ctx) {
    if this.screen == true && find_path_in_stage(me, SCREEN + "/Body") == this.screen_body {
        screen(this.screen_root, this.screen_body, false);
    }
    clear_hint(HUD);clear_objectives(HUD);clear_guided_hud_actions(HUD);
    clear_hint("school-telemetry");clear_objectives("school-telemetry");
}

fn number(v,digits) {let factor=10.0**digits;(round(v*factor)/factor).to_string()}
fn telemetry(state) {
    let e=state.e;
    let lines=[];
    let power="Solar "+number(get(e,"solar_power"),1)+" W · Battery net "+number(get(e,"battery_net_power"),1)+" W (+ charging)";
    let battery="Battery "+number(get(e,"soc")*100.0,1)+"% · "+number(get(e,"battery_voltage"),2)+" V";
    let data="Accepted "+number(get(e,"collected_mb"),1)+" MB · Stored "+number(get(e,"stored_gb")*1000.0,1)+" / 100 MB";
    let delivered="Delivered "+number(get(e,"delivered_mb"),1)+" MB · Lost "+number(get(e,"rejected_mb"),1)+" MB";
    let link=if get(e,"link_connected")>0.5 {"BASE IN SIGHT"}else{"BASE OCCLUDED"};
    link+=" · Actual "+number(get(e,"downlink_bps")/1.0e6,2)+" / capacity "+number(get(e,"link_capacity_bps")/1.0e6,2)+" Mbps";
    let mast="Mast pan "+number(get(e,"camera_pan_rad")*180.0/PI(),0)+"° / target "+number(get(e,"camera_pan_target_rad")*180.0/PI(),0)+"°";
    mast+=" · tilt "+number(get(e,"camera_tilt_rad")*180.0/PI(),0)+"° / target "+number(get(e,"camera_tilt_target_rad")*180.0/PI(),0)+"°";
    mast+=" · hold "+input_hint("auxiliary_1")+"/"+input_hint("auxiliary_2")+" tilt, "+input_hint("auxiliary_3")+"/"+input_hint("auxiliary_4")+" pan";
    let mode=if get(e,"science_bps")>1.0 {"SCIENCE CAMERAS ON"}else{"SCIENCE CAMERAS OFF"};
    mode+=" · "+if get(e,"hazard_bps")>1.0 {"HAZARDS ON"}else{"HAZARDS OFF"};
    mode+=" · "+if state.transmit {"RADIO ON"}else{"RADIO QUIET"};
    mode+=" · "+if get(e,"payload_permit")>0.5 {"PAYLOAD ON"}else{"PAYLOAD OFF"};
    if state.hud_groups.power {for text in [power,battery]{lines.push(#{text:text,state:"pending"});}}
    if state.hud_groups.data {for text in [data,delivered]{lines.push(#{text:text,state:"pending"});}}
    if state.hud_groups.comms {lines.push(#{text:link,state:"pending"});}
    if state.hud_groups.mast {lines.push(#{text:mast,state:"pending"});}
    if state.hud_groups.mode {lines.push(#{text:mode,state:"pending"});}
    if state.cutaway {
        lines.push(#{text:"Battery + solar → EPS → OBC → equipment",state:"active"});
        lines.push(#{text:"Cameras + dosimeter → recorder → RF → base",state:"active"});
        let loads="OBC "+number(get(e,"obc_power_w"),1)+" W · science "+number(get(e,"science_power_w"),1)+" W";
        loads+=" · hazards "+number(get(e,"hazard_power_w"),1)+" W · RF "+number(get(e,"radio_power_w"),1)+" W";
        lines.push(#{text:loads,state:"pending"});
        let radiation="Prescribed "+number(get(e,"environment_dose_uGy_h"),1)+" µGy/h · measured "+number(get(e,"radiation_uGy_h"),1)+" µGy/h";
        radiation+=" · "+if get(e,"radiation_valid")>0.5 {"VALID"}else{"INVALID / RETAINED"};
        lines.push(#{text:radiation,state:"pending"});
        lines.push(#{text:"Measured dose "+number(get(e,"radiation_dose_uGy"),3)+" µGy · prescribed exposure, not a forecast",state:"pending"});
    }
    hud_perspectives("school-telemetry",["sandbox_view"]);
    objectives_hud("school-telemetry",lines);
}

fn load_hud_groups() {
    let groups=#{power:true,data:false,comms:true,mast:false,mode:true};
    for key in groups.keys() {
        let saved=get_twin_setting("ui.school_hud_group_"+key);
        if saved!=() {groups[key]=saved;}
    }
    groups
}
// Which page of the mission panel is shown. Screen state, not a saved preference.
fn show_settings(open) {
    if !is_unattended() {checked(cmd("SetRuntimeUiValues",#{namespace:"school-rover-controls",values:#{settings_open:#{Bool:open}}}));}
}
fn show_stereo(me) {
    if is_unattended(){return;}
    let report=cmd_data("InspectCameraFeeds",#{});
    let views=report.views;
    let left=find_path_in_stage(me, ROOT+"/MastPan/MastTilt/StereoLeft");
    let right=find_path_in_stage(me, ROOT+"/MastPan/MastTilt/StereoRight");
    let right_view=();let primary=false;
    for view in views {if view.source==right && view.feed!=1{right_view=view.feed;}if view.feed==1{primary=true;}}
    let needed=if primary{0}else{1};if right_view==(){needed+=1;}
    if views.len()+needed>report.limit {notify_kind("Close a camera view before opening the stereo pair.","warn");return;}
    checked(cmd("SetCameraFeed",#{source:left,label:"STEREO LEFT · 23 cm baseline"}));
    if right_view==(){right_view=cmd_data("CreateCameraFeed",#{}).feed;}
    checked(cmd("SetCameraFeed",#{feed:right_view,source:right,label:"STEREO RIGHT · 23 cm baseline"}));
}

fn screen(root, body, on) {
    checked(cmd("SetSceneParticipation", #{
        colliders:[#{target:body, enabled:on}],
        occluders:[#{target:body, enabled:on}],
        views:[visibility(root, if on { #{Bool:#{value:true}} } else { "Clear" })]
    }));
}

fn photo_progress(state) {
    let rows=[];
    for i in 0..3 {let complete=state.photos.len()>i;rows.push(#{text:if complete {"Saved: "+state.photos[i].role+" · "+number(state.photos[i].range_m,1)+" m"}else{if i==0{"1 · Wide context, 18–30 m"}else if i==1{"2 · Close detail, 6–12 m, different side"}else{"3 · Third side, 6–30 m"}},state:if complete{"complete"}else if i==state.photos.len(){"active"}else{"pending"}});}
    rows.push(#{text:"Cameras off, buffer delivered, then Finish survey",state:if state.photo_complete{"complete"}else{"pending"}});
    objectives_hud(HUD,rows);
}
fn take_survey_photo(me,state) {
    if state.photo_complete || state.photos.len()>=3 {notify_kind("Three images are saved. Switch cameras off, transmit the buffer and finish the survey.","info");return state;}
    if state.photo_pending!=() {notify_kind("The current image is still saving.","info");return state;}
    let source=();let effects=();
    for view in cmd_data("InspectCameraFeeds",#{}).views {if view.feed==1 {source=if view.source==(){()}else{view.source.to_int()};effects=view.effects;}}
    let left=find_path_in_stage(me, ROOT+"/MastPan/MastTilt/StereoLeft");let right=find_path_in_stage(me, ROOT+"/MastPan/MastTilt/StereoRight");
    if source==() || (source!=left && source!=right) {notify_kind("Choose a mast stereo camera in the first camera window.","warn");return state;}
    if effects.mode!="Color" {notify_kind("Use Color mode for survey photographs; Depth remains available for navigation.","warn");return state;}
    let position=world_pos(source);let target=world_pos(find_path_in_stage(me, "/Traverse/SurveyTarget"));
    let delta=vsub(target,position);let range=vlen(delta);
    if range<6.0 {notify_kind("Photograph from at least 6 m away.","warn");return state;}
    let sight=query("Raycast",#{origin:position,dir:vscale(delta,1.0/range),max:range,exclude_sensors:true,solid:false});
    let facts=#{powered:get(state.e,"science_bps")>0.0,unobstructed:(!sight.hit || sight.distance>=range-1.8) && !query("TerrainRaycast",#{origin:position,target:target}).hit,position:position,target:target,forward:vec3_array(world_forward3(source)),previous:state.photos};
    let evidence=school_photo_survey::assess(facts);
    if !evidence.ok {notify_kind(evidence.reason,"warn");emit("school.photo.rejected",#{reason:evidence.reason});return state;}
    state.photo_sequence+=1;
    let request=me.to_string()+"-"+state.photo_sequence;
    let path="target/survey-"+request+".png";
    let result=cmd("CaptureCameraFeed",#{feed:1,path:path,request:request});
    if !result.ok {notify_kind("Photo capture rejected: "+result,"error");return state;}
    state.photo_pending=#{request:request,source:source,evidence:evidence};
    state
}
fn finish_survey(state) {
    if state.photo_complete {return state;}
    if state.photos.len()!=3 {notify_kind("Save all three distinct survey images first.","warn");return state;}
    if get(state.e,"science_bps")>0.0 || get(state.e,"stored_gb")>0.0001 {notify_kind("Switch science cameras off and transmit the retained buffer (below 0.1 MB).","warn");return state;}
    state.photo_complete=true;photo_progress(state);
    hint(HUD,"SURVEY COMPLETE · Compare scale, parallax and shadows in the three saved images. Explain which view best resolves the boulder shape, and why.");
    emit("school.photo.result",#{photos:state.photos,delivered_mb:get(state.e,"delivered_mb"),soc:get(state.e,"soc")});
    state
}
