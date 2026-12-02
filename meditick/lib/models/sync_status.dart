enum SyncStatus {
  synced,
  pendingCreate,
  pendingUpdate,
  pendingDelete,
  failed;

  bool get isPending => this != SyncStatus.synced;

  static SyncStatus fromName(String? value) {
    for (final status in SyncStatus.values) {
      if (status.name == value) return status;
    }
    return SyncStatus.pendingCreate;
  }
}
