// Classroom evidence policy. All geometry inputs are explicit SI world values.
// Slot 1: wide context; slot 2: close detail; slot 3: another side.
fn assess(facts) {
    if !facts.powered {return #{ok:false,reason:"Switch science cameras on and restore payload power."};}
    if !facts.unobstructed {return #{ok:false,reason:"The survey boulder is occluded. Find a clear sight line."};}
    let delta=[];let range2=0.0;let forward2=0.0;let dot=0.0;
    for i in 0..3 {let d=facts.target[i]-facts.position[i];delta.push(d);range2+=d*d;forward2+=facts.forward[i]*facts.forward[i];dot+=d*facts.forward[i];}
    let range=sqrt(range2);
    if range<6.0 || range>30.0 {return #{ok:false,reason:"Photograph from 6–30 m away."};}
    if forward2<0.99 || dot/sqrt(range2*forward2)<cos(12.0*PI()/180.0) {return #{ok:false,reason:"Aim the mast: keep the boulder within 12° of image centre."};}
    let slot=facts.previous.len();
    if slot==0 && range<18.0 {return #{ok:false,reason:"First take a wide context image from 18–30 m."};}
    if slot==1 && range>12.0 {return #{ok:false,reason:"Now drive closer: take a detail image from 6–12 m."};}
    let bearing=[facts.position[0]-facts.target[0],facts.position[2]-facts.target[2]];
    let bearing_length=sqrt(bearing[0]*bearing[0]+bearing[1]*bearing[1]);
    for previous in facts.previous {
        let travel2=0.0;for i in 0..3 {let d=facts.position[i]-previous.position[i];travel2+=d*d;}
        let old=[previous.position[0]-facts.target[0],previous.position[2]-facts.target[2]];
        let old_length=sqrt(old[0]*old[0]+old[1]*old[1]);
        if travel2<25.0 || bearing_length<0.01 || old_length<0.01
            || (bearing[0]*old[0]+bearing[1]*old[1])/(bearing_length*old_length)>cos(35.0*PI()/180.0) {
            return #{ok:false,reason:"Drive at least 5 m and photograph a different side (35° around the boulder). Repeated views do not count."};
        }
    }
    #{ok:true,range_m:range,position:facts.position,role:if slot==0{"wide context"}else if slot==1{"close detail"}else{"third side"}}
}
