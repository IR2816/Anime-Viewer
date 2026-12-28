enum CollectionStatus {
  watching('Sedang ditonton'),
  completed('Selesai'),
  paused('Ditunda'),
  dropped('Berhenti');

  final String label;
  const CollectionStatus(this.label);
}
