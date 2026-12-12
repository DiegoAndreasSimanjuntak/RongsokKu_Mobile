// Retain the app's existing estimate of 1.75 kg CO2 avoided per kg recovered.
const double kCo2AvoidedPerKgRecovered = 1.75;

// Tree equivalency uses an approximate 48 lb of CO2 absorbed per year,
// converted to kilograms; it is an illustration, not a local measurement.
const double kPoundsToKilograms = 0.45359237;
const double kTreeAnnualCo2AbsorptionKg = 48 * kPoundsToKilograms;
