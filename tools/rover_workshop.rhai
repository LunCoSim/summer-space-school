// Shared semantic entry point for facilitator tools and the guided HUD.
fn action(id) { emit("school.workshop.action", #{action: "school."+id}); }
fn begin() { action("trial_start"); }
fn finish() { action("trial_finish"); }
fn next_demo_step() { action("intro"); }

fn take_survey_photo() { action("photo"); }
fn finish_survey() { action("photo_finish"); }
