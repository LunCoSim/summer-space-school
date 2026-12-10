within ;
model SchoolRecorder "Camera and science data into powered nonvolatile memory"
  parameter Real capacity_gb = 8;
  LunCo.Electrical.Pin p;
  LunCo.Storage.MassMemory memory(capacity_gb=capacity_gb);
  output Real stored_data_gb;
  output Real free_capacity_gb;
  output Real powered;
  output Real heat_w;
  output Real power_draw_w;
  input Real science_bps;
  input Real hazards_bps;
  input Real radiation_bps;
  input Real downlink_capacity_bps;
  output Real offered_bps;
  output Real delivered_bps;
  output Real rejected_bps;
  output Real collected_mb(start=0, fixed=true) "Accepted camera and instrument data, decimal MB";
  output Real delivered_mb(start=0, fixed=true);
  output Real rejected_mb(start=0, fixed=true);
equation
  assert(science_bps >= 0 and hazards_bps >= 0 and radiation_bps >= 0
    and downlink_capacity_bps >= 0, "Recorder rates must be nonnegative");
  offered_bps = science_bps+hazards_bps+radiation_bps;
  memory.write_rate_gbps = offered_bps/1.0e9;
  memory.read_rate_gbps = downlink_capacity_bps/1.0e9;
  delivered_bps = memory.delivered_read_rate_gbps*1.0e9;
  rejected_bps = memory.rejected_write_rate_gbps*1.0e9;
  der(collected_mb) = (offered_bps-rejected_bps)/8.0e6;
  der(delivered_mb) = delivered_bps/8.0e6;
  der(rejected_mb) = rejected_bps/8.0e6;
  connect(p,memory.p);
  stored_data_gb = memory.stored_data_gb;
  free_capacity_gb = memory.free_capacity_gb;
  powered = memory.powered;
  heat_w = memory.heat_w;
  power_draw_w = memory.power_draw_w;
end SchoolRecorder;
