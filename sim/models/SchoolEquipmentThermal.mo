within ;
model SchoolEquipmentThermal "Equipment dissipation and radiative cooling study"
  input Real computer_heat_w;
  input Real camera_heat_w;
  input Real hazards_heat_w;
  input Real radiation_heat_w;
  input Real memory_heat_w;
  input Real mast_heat_w;
  input Real eps_heat_w;
  input Real transmitter_heat_w;
  output Real temperature_k;
  output Real rejected_heat_w;
  LunCo.Thermal.ThermalMass mass(c_th=18000,T_init=293.15);
  LunCo.Thermal.Radiator radiator(area=0.12,emissivity=0.85,T_sink=220);
  LunCo.Thermal.HeatLoad load;
equation
  load.heat_w = computer_heat_w+camera_heat_w+hazards_heat_w+radiation_heat_w
    +memory_heat_w+mast_heat_w+eps_heat_w+transmitter_heat_w;
  connect(load.port,mass.port);
  connect(radiator.port,mass.port);
  temperature_k = mass.temp_k;
  rejected_heat_w = radiator.heat_rejection_w;
end SchoolEquipmentThermal;
