within ;
model SchoolEPS "Passive power distribution; battery remains the voltage owner"
  parameter Real harness_resistance_ohm = 0.04;
  parameter Real shed_soc = 0.15;
  parameter Real restore_soc = 0.20;
  input Real battery_soc;
  input Real payload_request;
  output Real payload_permit;
  output Real bus_voltage_v;
  output Real payload_voltage_v;
  output Real heat_w;
  output Real current_a;
  LunCo.Electrical.Pin p;
  LunCo.Electrical.Pin essential;
  LunCo.Electrical.Pin payload;
protected
  Boolean admitted(start=true, fixed=true);
equation
  assert(harness_resistance_ohm > 0 and shed_soc >= 0 and restore_soc > shed_soc
    and restore_soc <= 1, "EPS requires positive harness resistance and ordered SOC thresholds");
  admitted = battery_soc >= restore_soc or (pre(admitted) and battery_soc > shed_soc);
  payload_permit = if admitted and payload_request > 0.5 then 1.0 else 0.0;
  essential.v = p.v + harness_resistance_ohm*essential.i;
  if payload_permit > 0.5 then
    payload.v = p.v + harness_resistance_ohm*payload.i;
  else
    payload.v = 0;
  end if;
  p.i + essential.i + payload.i = 0;
  heat_w = p.v*p.i + essential.v*essential.i + payload.v*payload.i;
  current_a = p.i;
  bus_voltage_v = essential.v;
  payload_voltage_v = payload.v;
end SchoolEPS;
