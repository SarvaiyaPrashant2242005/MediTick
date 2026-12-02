enum DoseStatus {
  scheduled,
  taken,
  skipped,
  missed;

  static DoseStatus fromName(String? value) {
    for (final status in DoseStatus.values) {
      if (status.name == value) return status;
    }
    return DoseStatus.scheduled;
  }
}
