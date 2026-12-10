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
  input Real enable;
  output Real pan_rad;
  output Real tilt_rad;
  output Real heat_w;
  LunCo.Pointing.ServoAxis pan(tau=tau);
  LunCo.Pointing.ServoAxis tilt(tau=tau);
protected
  Real pan_rate;
  Real tilt_rate;
equation
  assert(tau > 0 and slew_rad_s > 0 and pan_limit_rad > 0 and tilt_limit_rad > 0,
    "Mast requires positive time constant, slew rate and travel limits");
  assert(p_controller_w >= 0 and p_axis_slew_w >= 0, "Mast electrical demand coefficients must be nonnegative");
  pan_rate = powered*max(0.0,min(1.0,enable))*max(-slew_rad_s,min(slew_rad_s,
    (max(-pan_limit_rad,min(pan_limit_rad,pan_command_rad))-pan.angle)/tau));
  tilt_rate = powered*max(0.0,min(1.0,enable))*max(-slew_rad_s,min(slew_rad_s,
    (max(-tilt_limit_rad,min(tilt_limit_rad,tilt_command_rad))-tilt.angle)/tau));
  pan.cmd = pan.angle+tau*pan_rate;
  tilt.cmd = tilt.angle+tau*tilt_rate;
  pan_rad = pan.angle;
  tilt_rad = tilt.angle;
  requested_power_w = p_controller_w+p_axis_slew_w*(abs(pan_rate)+abs(tilt_rate))/slew_rad_s;
  heat_w = power_draw_w;
end SchoolMastDrive;
