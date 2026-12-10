within ;
model SchoolComputer "Powered OBC command and payload enable allocation"
  extends LunCo.Electrical.OnboardComputer;
  input Real science_request;
  input Real hazard_request;
  input Real payload_permit;
  input Real transmit_request;
  output Real science_enable;
  output Real hazard_enable;
  output Real transmit_enable;
equation
  science_enable = powered*payload_permit*max(0.0,min(1.0,science_request));
  hazard_enable = powered*max(0.0,min(1.0,hazard_request));
  transmit_enable = powered*payload_permit*max(0.0,min(1.0,transmit_request));
end SchoolComputer;
