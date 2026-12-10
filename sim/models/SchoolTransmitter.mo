within ;
model SchoolTransmitter "OBC-authorized RF service with physical amplifier standby power"
  LunCo.Electrical.Pin p;
  LunCo.Comms.Transmitter amplifier;
  input Real enable;
  input Real tx_active;
  output Real available_rf_power_w;
  output Real power_draw_w;
  output Real heat_w;
  output Real powered;
equation
  connect(p,amplifier.p);
  amplifier.tx_active = max(0.0,min(1.0,enable))*tx_active;
  available_rf_power_w = max(0.0,min(1.0,enable))*amplifier.available_rf_power_w;
  power_draw_w = amplifier.power_draw_w;
  heat_w = amplifier.heat_w;
  powered = amplifier.powered;
end SchoolTransmitter;
