enum MedicineFrequency {
  daily,
  specificDays,
  everyXDays,
  asNeeded;

  String get label {
    switch (this) {
      case MedicineFrequency.daily:
        return 'Every day';
      case MedicineFrequency.specificDays:
        return 'Specific weekdays';
      case MedicineFrequency.everyXDays:
        return 'Every N days';
      case MedicineFrequency.asNeeded:
        return 'As needed';
    }
  }

  static MedicineFrequency fromName(String? value) {
    for (final freq in MedicineFrequency.values) {
      if (freq.name == value) return freq;
    }
    return MedicineFrequency.daily;
  }
}
