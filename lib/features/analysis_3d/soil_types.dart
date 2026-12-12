/// Soil presets used by the depth estimate. The factors are rough, empirical
/// multipliers (1.0 = neutral) - calibrate them against your own field tests.
class SoilType {
  final String id, en, ar;
  final double factor;
  const SoilType(this.id, this.en, this.ar, this.factor);
}

const soilTypes = <SoilType>[
  SoilType('neutral', 'Neutral', 'متعادلة', 1.00),
  SoilType('sandy', 'Sandy soil', 'تربة رملية', 1.05),
  SoilType('clay', 'Clay soil', 'تربة طينية', 0.85),
  SoilType('silt', 'Silt', 'طمي', 0.95),
  SoilType('rocky', 'Rocky / stony', 'تربة صخرية', 1.10),
  SoilType('basaltic', 'Basaltic soil', 'تربة بازلتية', 0.80),
  SoilType('limestone', 'Limestone soil', 'تربة كلسية', 1.05),
  SoilType('dry', 'Dry soil', 'تربة جافة', 1.05),
  SoilType('wet', 'Wet soil', 'تربة رطبة', 0.90),
  SoilType('saline', 'Saline soil', 'تربة مالحة', 0.85),
  SoilType('organic', 'Organic soil', 'تربة عضوية', 1.00),
  SoilType('agri', 'Agricultural soil', 'تربة زراعية', 1.00),
  SoilType('gravel', 'Gravelly soil', 'تربة حصوية', 1.05),
  SoilType('concrete', 'Concrete surface', 'سطح خرساني', 1.10),
];
