within ;
model SchoolMastDrive "Powered, rate-limited two-axis camera pointing"
  extends LunCo.Electrical.RegulatedLoad;
  parameter Real tau = 0.35;
  parameter Real slew_rad_s = 0.35;
  parameter Real pan_limit_rad = 3.141592653589793;
  parameter Real tilt_limit_rad = 3.141592653589793;
  parameter Real p_controller_w(unit="W") = 0.4 "Powered drive-controller standby";
  parameter Real p_axis_slew_w(unit="W") = 8.0 "Additional input per axis at full slew";
  input Real pan_command_rad;
  input Real tilt_command_rad;
  input Real pan_jog "Held pan demand from -1 to 1; moves the target at the slew rate";
  input Real tilt_jog "Held tilt demand from -1 to 1; moves the target at the slew rate";
  input Real enable;
  output Real pan_target_rad "Commanded angle plus held-jog offset, within travel";
  output Real tilt_target_rad "Commanded angle plus held-jog offset, within travel";
  output Real pan_rad;
  output Real tilt_rad;
  output Real heat_w;
  LunCo.Pointing.ServoAxis pan(tau=tau);
  LunCo.Pointing.ServoAxis tilt(tau=tau);
protected
  Real pan_rate;
  Real tilt_rate;
  Real active;
  Real pan_offset(start=0, fixed=true);
  Real tilt_offset(start=0, fixed=true);
equation
  assert(tau > 0 and slew_rad_s > 0 and pan_limit_rad > 0 and tilt_limit_rad > 0,
    "Mast requires positive time constant, slew rate and travel limits");
  assert(p_controller_w >= 0 and p_axis_slew_w >= 0, "Mast electrical demand coefficients must be nonnegative");
  active = powered*max(0.0,min(1.0,enable));
  // A held jog moves the target, not the axis: the servo keeps its slew limit,
  // and the offset stops at the travel limits instead of winding up beyond them.
  der(pan_offset) = active*min(5*(pan_limit_rad-(pan_command_rad+pan_offset)),
    max(-5*(pan_limit_rad+pan_command_rad+pan_offset), slew_rad_s*max(-1.0,min(1.0,pan_jog))));
  der(tilt_offset) = active*min(5*(tilt_limit_rad-(tilt_command_rad+tilt_offset)),
    max(-5*(tilt_limit_rad+tilt_command_rad+tilt_offset), slew_rad_s*max(-1.0,min(1.0,tilt_jog))));
  pan_target_rad = max(-pan_limit_rad,min(pan_limit_rad,pan_command_rad+pan_offset));
  tilt_target_rad = max(-tilt_limit_rad,min(tilt_limit_rad,tilt_command_rad+tilt_offset));
  pan_rate = active*max(-slew_rad_s,min(slew_rad_s,(pan_target_rad-pan.angle)/tau));
  tilt_rate = active*max(-slew_rad_s,min(slew_rad_s,(tilt_target_rad-tilt.angle)/tau));
  pan.cmd = pan.angle+tau*pan_rate;
  tilt.cmd = tilt.angle+tau*tilt_rate;
  pan_rad = pan.angle;
  tilt_rad = tilt.angle;
  requested_power_w = p_controller_w+p_axis_slew_w*(abs(pan_rate)+abs(tilt_rate))/slew_rad_s;
  heat_w = power_draw_w;
end SchoolMastDrive;
