within ;
model SchoolRadiationMeter "Scenario-driven dosimeter with response and dead-time losses"
  extends LunCo.Electrical.RegulatedLoad;
  parameter Real response_s = 2.0;
  parameter Real sensitivity_cps_per_uGy_h = 5.0;
  parameter Real dead_time_s = 0.0001;
  input Real environment_dose_uGy_h;
  input Real active;
  output Real valid;
  output Real counts_per_s;
  output Real measured_dose_uGy_h(start=0, fixed=true);
  output Real accumulated_dose_uGy(start=0, fixed=true);
  output Real physical_dose_uGy(start=0, fixed=true);
  output Real data_rate_bps;
  output Real heat_w;
protected
  Real true_counts_per_s;
equation
  assert(response_s > 0 and sensitivity_cps_per_uGy_h > 0 and dead_time_s >= 0
    and environment_dose_uGy_h >= 0, "Dosimeter requires nonnegative dose and valid response coefficients");
  valid = powered*max(0.0,min(1.0,active));
  true_counts_per_s = environment_dose_uGy_h*sensitivity_cps_per_uGy_h;
  counts_per_s = valid*true_counts_per_s/(1.0+true_counts_per_s*dead_time_s);
  der(measured_dose_uGy_h) = valid*(counts_per_s/sensitivity_cps_per_uGy_h-measured_dose_uGy_h)/response_s;
  der(accumulated_dose_uGy) = valid*measured_dose_uGy_h/3600.0;
  der(physical_dose_uGy) = environment_dose_uGy_h/3600.0;
  data_rate_bps = 256.0*valid;
  requested_power_w = 0.2+1.8*max(0.0,min(1.0,active));
  heat_w = power_draw_w;
end SchoolRadiationMeter;
